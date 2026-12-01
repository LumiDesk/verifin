import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/widgets/widget_catalog.dart';
import 'package:verifin/app/widgets/widget_instance_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const app = MethodChannel('verifin/app');

  const booksJson = '[{"id":"book-1","name":"个人"},{"id":"book-2","name":"旅行"}]';

  void mockChannels({
    String? storedConfig,
    bool saveReturnsTrue = true,
    List<String>? calls,
  }) {
    var stored = storedConfig;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, (call) async {
          calls?.add('app:${call.method}');
          switch (call.method) {
            case 'widgetConfigurationId':
              return 42;
            case 'widgetConfigurationInfo':
              return <String, Object?>{
                'widgetId': 42,
                'template': 'net_worth',
                'provider': 'top.talyra42.verifin.NetWorthWidgetProvider',
                'widthDp': 130,
                'heightDp': 220,
              };
            case 'readWidgetBooks':
              return booksJson;
            case 'readWidgetConfig':
              return stored;
            case 'writeWidgetConfig':
              stored = (call.arguments as Map)['config'] as String;
              return saveReturnsTrue;
          }
          return null;
        });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(app, null);
  });

  test('读取已保存的实例配置：账本、外观与指标', () async {
    mockChannels(
      storedConfig: jsonEncode(<String, String>{
        'bookId': 'book-2',
        'appearance': 'dark',
        'metric': 'assets',
      }),
    );
    final session = await WidgetSetupSession.load();
    expect(session.widgetId, 42);
    expect(session.template, WidgetTemplate.netWorth);
    expect(session.books, <String, String>{'book-1': '个人', 'book-2': '旅行'});
    expect(session.widthDp, 130);
    expect(session.heightDp, 220);
    expect(session.config?.bookId, 'book-2');
    expect(session.config?.appearance, WidgetAppearance.dark);
    expect(session.metricKey, WidgetNetWorthMetric.assets.key);
  });

  test('未配置的实例不替用户挑账本，外观与指标回退默认值', () async {
    mockChannels();
    final session = await WidgetSetupSession.load();
    expect(session.config, isNull);
    expect(WidgetAppearance.fallback, WidgetAppearance.system);
    expect(session.metricKey, WidgetTemplate.netWorth.defaultMetricKey);
  });

  test('保存前必须选好本账本内的账本与模板内指标，写回后校验再刷新实例', () async {
    final calls = <String>[];
    mockChannels(calls: calls);
    final session = await WidgetSetupSession.load();

    await expectLater(
      session.save(
        const WidgetInstanceConfig(
          bookId: 'missing',
          appearance: WidgetAppearance.light,
          metric: 'net',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      session.save(
        const WidgetInstanceConfig(
          bookId: 'book-1',
          appearance: WidgetAppearance.light,
          // 趋势指标不属于净资产模板，必须被拒绝。
          metric: 'last30',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(calls, isNot(contains('app:writeWidgetConfig')));

    await session.save(
      const WidgetInstanceConfig(
        bookId: 'book-1',
        appearance: WidgetAppearance.light,
        metric: 'net',
      ),
    );
    expect(calls.where((call) => call == 'app:writeWidgetConfig').length, 1);
    expect(calls, contains('app:refreshWidgetInstance'));
    expect(calls, contains('app:finishWidgetConfiguration'));
  });

  test('写配置失败时不刷新实例、也不向宿主确认成功', () async {
    final calls = <String>[];
    mockChannels(calls: calls, saveReturnsTrue: false);
    final session = await WidgetSetupSession.load();

    await expectLater(
      session.save(
        const WidgetInstanceConfig(
          bookId: 'book-1',
          appearance: WidgetAppearance.light,
          metric: 'net',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(calls, contains('app:writeWidgetConfig'));
    expect(calls, isNot(contains('app:refreshWidgetInstance')));
    expect(calls, isNot(contains('app:finishWidgetConfiguration')));
  });

  test('样式与指标字段可往返，旧配置按模板映射历史字段', () {
    const config = WidgetInstanceConfig(
      bookId: 'book-1',
      appearance: WidgetAppearance.dark,
      surface: WidgetSurfaceStyle.soft,
      opacity: 85,
      hideAmounts: true,
      metric: 'assets',
      backgroundImage: 'data:image/jpeg;base64,AAAA',
    );
    final decoded = WidgetInstanceConfig.decode(config.encode())!;
    expect(decoded.surface, WidgetSurfaceStyle.soft);
    expect(decoded.opacity, 85);
    expect(decoded.hideAmounts, isTrue);
    expect(decoded.metric, 'assets');
    expect(decoded.metricFor(WidgetTemplate.netWorth), 'assets');
    expect(decoded.backgroundImage, 'data:image/jpeg;base64,AAAA');

    // 旧配置没有 metric：按模板各自的历史字段回退（两个字段可同时存在）。
    final legacy = WidgetInstanceConfig.decode(
      '{"bookId":"book-1","trendDays":7,"budgetMetric":"used"}',
    )!;
    expect(legacy.metricFor(WidgetTemplate.trend), 'last7');
    expect(legacy.metricFor(WidgetTemplate.budget), 'used');
    expect(legacy.metricFor(WidgetTemplate.quickEntry), 'today');
    expect(legacy.metricFor(WidgetTemplate.netWorth), 'net');
    expect(legacy.surface, WidgetSurfaceStyle.defaultSurface);
    expect(legacy.opacity, 100);
    expect(legacy.hideAmounts, isFalse);

    // 新字段优先；已移除的 accent 键必须继续被忽略。
    final mixed = WidgetInstanceConfig.decode(
      '{"bookId":"b","metric":"month","trendDays":7,"accent":"mint"}',
    )!;
    expect(mixed.metricFor(WidgetTemplate.trend), 'month');
    expect(mixed.metricFor(WidgetTemplate.netWorth), 'net');
  });

  test('配置编码可往返，损坏或缺失账本一律视为未配置', () {
    const config = WidgetInstanceConfig(
      bookId: 'book-1',
      appearance: WidgetAppearance.dark,
      metric: 'used',
    );
    final decoded = WidgetInstanceConfig.decode(config.encode())!;
    expect(decoded.bookId, 'book-1');
    expect(decoded.appearance, WidgetAppearance.dark);
    expect(decoded.metric, 'used');

    expect(WidgetInstanceConfig.decode(null), isNull);
    expect(WidgetInstanceConfig.decode(''), isNull);
    expect(WidgetInstanceConfig.decode('not json'), isNull);
    expect(WidgetInstanceConfig.decode('{"bookId":""}'), isNull);
    expect(
      WidgetInstanceConfig.decode('{"bookId":"b"}')!.appearance,
      WidgetAppearance.system,
    );
  });
}
