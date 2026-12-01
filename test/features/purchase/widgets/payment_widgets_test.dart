import 'package:ekp_api/ekp_api.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_kkm/core/providers/platform_providers.dart';
import 'package:mobile_kkm/core/theme/app_theme.dart';
import 'package:mobile_kkm/features/purchase/models/payment_methods.dart';
import 'package:mobile_kkm/features/purchase/widgets/payment_widgets.dart';
import 'package:mobile_kkm/l10n/app_localizations.dart';

import '../../../support/harness.dart';
import '../../../support/sample_data.dart';

final _list = BankListResponse.fromJson(apiFixture('banks'));

/// Check and pay's method list (29c) as the screen builds it; [ios] picks
/// the wallet, as the screen does.
Future<void> _pump(
  WidgetTester tester, {
  String locale = 'en',
  bool dark = false,
  bool ios = false,
  String? selected,
  String? lastUsed,
  double textScale = 1,
  void Function(String id)? onSelect,
  VoidCallback? onBank,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final methods = PaymentMethods.from(_list, ios: ios);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [paymentLogosProvider.overrideWithValue(FakePaymentLogos())],
      child: MaterialApp(
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        locale: Locale(locale),
        localizationsDelegates: const [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: MethodList(
              children: [
                for (final bank in methods.tiles)
                  PaymentMethodRow(
                    bank: bank,
                    selected: bank.id == selected,
                    lastUsed: bank.id == lastUsed,
                    onTap: () => onSelect?.call(bank.id!),
                  ),
                BankTransferRow(
                  bank: methods.isBank(selected) ? methods.byId(selected) : null,
                  lastUsed: methods.isBank(lastUsed) && lastUsed == selected,
                  onTap: () => onBank?.call(),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _tick => find.byIcon(Symbols.check_circle_rounded);

/// The row's own surface: the [Material] of the row holding [text].
Rect _rowOf(WidgetTester tester, Finder text) =>
    tester.getRect(find.ancestor(of: text, matching: find.byType(Material)).first);

void main() {
  testWidgets('frame 1: Android, EN, light, nothing chosen', (tester) async {
    await _pump(tester);

    final names = ['BLIK', 'Google Pay', 'Karta płatnicza', 'Bank transfer'];
    final rows = [for (final name in names) _rowOf(tester, find.text(name))];
    for (var i = 0; i < rows.length; i++) {
      expect(rows[i].height, greaterThanOrEqualTo(60), reason: names[i]);
      if (i > 0) {
        expect(rows[i].top - rows[i - 1].bottom, moreOrLessEquals(2), reason: names[i]);
        expect(rows[i].width, rows[0].width);
      }
    }
    expect(find.text('Apple Pay'), findsNothing);
    expect(find.text('Choose your bank'), findsOneWidget);
    expect(find.byIcon(Symbols.chevron_right_rounded), findsOneWidget);
    expect(_tick, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('frame 2: a bank from the sheet, used last: Change at the end, no tick', (tester) async {
    await _pump(tester, selected: '160', lastUsed: '160');

    expect(find.text('mBank'), findsOneWidget);
    expect(find.text('Bank transfer'), findsOneWidget);
    expect(find.text('Last used'), findsOneWidget);
    expect(find.text('Choose your bank'), findsNothing);
    expect(find.byIcon(Symbols.chevron_right_rounded), findsNothing);
    expect(find.descendant(of: find.byType(BankTransferRow), matching: find.byType(LogoPlate)), findsOneWidget);
    // Change says the row is chosen; no tick anywhere.
    expect(_tick, findsNothing);

    final change = tester.getRect(find.text('Change'));
    final row = _rowOf(tester, find.text('mBank'));
    expect(change.center.dy, moreOrLessEquals(row.center.dy, epsilon: 0.5));
    // The row's 8 end padding, then the label's own 8.
    expect(change.right, moreOrLessEquals(row.right - 16, epsilon: 0.5));
    expect(change.left, greaterThan(tester.getRect(find.text('mBank')).right));
  });

  testWidgets('the tick on a quick row: inline at the end, centred, 22', (tester) async {
    await _pump(tester, selected: '103');

    final tick = tester.getRect(_tick);
    final row = _rowOf(tester, find.text('Karta płatnicza'));
    expect(tick.size, const Size(22, 22));
    expect(tick.center.dy, moreOrLessEquals(row.center.dy, epsilon: 0.5));
    // 8 end padding, then the tick's own 4.
    expect(tick.right, moreOrLessEquals(row.right - 12, epsilon: 0.5));
    expect(tick.left, greaterThan(tester.getRect(find.text('Karta płatnicza')).right));
  });

  testWidgets('frame 3: iOS, PL, dark, card chosen and used last', (tester) async {
    await _pump(tester, locale: 'pl', dark: true, ios: true, selected: '103', lastUsed: '103');

    expect(find.text('Apple Pay'), findsOneWidget);
    expect(find.text('Google Pay'), findsNothing);
    expect(find.text('Ostatnio używana'), findsOneWidget);
    expect(find.text('Przelew bankowy'), findsOneWidget);
    expect(find.text('Wybierz swój bank'), findsOneWidget);
    final card = find.ancestor(of: find.text('Karta płatnicza'), matching: find.byType(PaymentMethodRow));
    expect(find.descendant(of: card, matching: _tick), findsOneWidget);
    expect(_tick, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the other combinations render: iOS EN dark, Android PL light', (tester) async {
    await _pump(tester, dark: true, ios: true, selected: '150');
    expect(find.text('Apple Pay'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pump(tester, locale: 'pl', selected: '166');
    expect(find.text('Google Pay'), findsOneWidget);
    expect(find.text('Przelew bankowy'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Polish at twice the text size, a long bank name: wraps, never overflows', (tester) async {
    // Credit Agricole Polska SA.
    await _pump(tester, locale: 'pl', textScale: 2, selected: '116', lastUsed: '116');
    expect(tester.takeException(), isNull);

    final name = find.text('Credit Agricole Polska SA');
    expect(name, findsOneWidget);
    final style = tester.widget<Text>(name);
    expect(style.overflow, isNot(TextOverflow.ellipsis));
    expect(style.maxLines, isNull);
    // The name takes more than one line rather than being cut.
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: name, matching: find.byType(RichText)));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.getSize(name).height, greaterThan(18 * 2 * 1.5));
    expect(_tick, findsNothing);
    expect(tester.getRect(find.text('Zmień')).overlaps(tester.getRect(name)), isFalse);
  });

  testWidgets('taps: a quick row selects it; anywhere on the bank row opens the sheet', (tester) async {
    final picked = <String>[];
    var sheets = 0;
    await _pump(tester, onSelect: picked.add, onBank: () => sheets++);

    await tester.tap(find.text('BLIK'));
    await tester.tap(find.text('Karta płatnicza'));
    expect(picked, ['150', '103']);

    await tester.tap(find.text('Bank transfer'));
    await tester.tap(find.byIcon(Symbols.chevron_right_rounded));
    expect(sheets, 2);

    await _pump(tester, selected: '160', onSelect: picked.add, onBank: () => sheets++);
    await tester.tap(find.text('Change'));
    await tester.tap(find.text('mBank'));
    expect(sheets, 4);
    expect(picked, ['150', '103']);
  });

  testWidgets('semantics: quick rows a radio group, bank row a button, tick decorative', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, selected: '150');

    expect(
      tester.getSemantics(find.byType(PaymentMethodRow).first),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.byType(PaymentMethodRow).at(1)),
      isSemantics(isSelected: false, isInMutuallyExclusiveGroup: true, hasTapAction: true),
    );

    // The tick adds nothing: the selection is said by the row's state.
    expect(find.descendant(of: find.byType(ExcludeSemantics), matching: _tick), findsOneWidget);

    await _pump(tester, selected: '160', lastUsed: '160');
    expect(
      tester.getSemantics(find.byType(BankTransferRow)),
      isSemantics(isButton: true, isSelected: true, hasTapAction: true),
    );
    handle.dispose();
  });
}
