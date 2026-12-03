import 'package:dance/app/shell_tabs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('visibleShellTabs', () {
    test('showPoints=true shows all seven tabs in branch order', () {
      final tabs = visibleShellTabs(showPoints: true);

      expect(tabs.map((tab) => tab.label), [
        'Абонементы',
        'Расписание',
        'Посещения',
        'Покупки',
        'Баллы',
        'Товары за баллы',
        'Записи',
      ]);
      expect(tabs.map((tab) => tab.branchIndex), [0, 1, 2, 3, 4, 5, 6]);
    });

    test('showPoints=false hides bonuses and products', () {
      final tabs = visibleShellTabs(showPoints: false);

      expect(tabs.map((tab) => tab.label), [
        'Абонементы',
        'Расписание',
        'Посещения',
        'Покупки',
        'Записи',
      ]);
      expect(tabs.map((tab) => tab.branchIndex), [0, 1, 2, 3, 6]);
    });

    test('schedule sits immediately after subscriptions', () {
      final tabs = visibleShellTabs(showPoints: true);
      final schedule = tabs.singleWhere(
        (tab) => tab.branchIndex == scheduleBranchIndex,
      );
      final home = tabs.singleWhere(
        (tab) => tab.branchIndex == homeBranchIndex,
      );

      expect(tabs.indexOf(schedule), tabs.indexOf(home) + 1);
      expect(schedule.label, 'Расписание');
    });

    test('products destination sits right before bookings', () {
      final tabs = visibleShellTabs(showPoints: true);
      final products = tabs.singleWhere(
        (tab) => tab.branchIndex == productsBranchIndex,
      );

      expect(products.label, 'Товары за баллы');
      expect(products.icon, Icons.inventory_2_outlined);
      expect(products.selectedIcon, Icons.inventory_2);
      expect(
        tabs.indexOf(products),
        tabs.indexOf(
              tabs.singleWhere((tab) => tab.branchIndex == bookingsBranchIndex),
            ) -
            1,
      );
    });

    test('every tab has a non-empty label and distinct branch', () {
      final tabs = visibleShellTabs(showPoints: true);
      final branches = tabs.map((tab) => tab.branchIndex).toSet();

      expect(branches.length, tabs.length);
      expect(tabs.every((tab) => tab.label.trim().isNotEmpty), isTrue);
    });
  });

  group('visibleTabIndexForBranch', () {
    test('showPoints=true maps branch to itself', () {
      for (var branch = 0; branch <= 6; branch++) {
        expect(visibleTabIndexForBranch(branch, showPoints: true), branch);
      }
    });

    test('showPoints=false maps bookings branch 6 to visible index 4', () {
      expect(visibleTabIndexForBranch(0, showPoints: false), 0);
      expect(visibleTabIndexForBranch(1, showPoints: false), 1);
      expect(visibleTabIndexForBranch(2, showPoints: false), 2);
      expect(visibleTabIndexForBranch(3, showPoints: false), 3);
      expect(visibleTabIndexForBranch(4, showPoints: false), -1);
      expect(visibleTabIndexForBranch(5, showPoints: false), -1);
      expect(visibleTabIndexForBranch(6, showPoints: false), 4);
    });
  });

  group('branchIndexForVisibleTab', () {
    test('showPoints=true maps visible index to same branch', () {
      expect(
        [
          for (var i = 0; i < 7; i++)
            branchIndexForVisibleTab(i, showPoints: true),
        ],
        [0, 1, 2, 3, 4, 5, 6],
      );
    });

    test('showPoints=false maps last visible tab to bookings branch', () {
      expect(
        [
          for (var i = 0; i < 5; i++)
            branchIndexForVisibleTab(i, showPoints: false),
        ],
        [0, 1, 2, 3, 6],
      );
    });

    test('returns null for out-of-range visible index', () {
      expect(branchIndexForVisibleTab(-1, showPoints: true), isNull);
      expect(branchIndexForVisibleTab(7, showPoints: true), isNull);
      expect(branchIndexForVisibleTab(-1, showPoints: false), isNull);
      expect(branchIndexForVisibleTab(5, showPoints: false), isNull);
    });
  });

  group('hiddenBranchFallback', () {
    test('showPoints=true never falls back', () {
      for (var branch = 0; branch <= 6; branch++) {
        expect(hiddenBranchFallback(branch, showPoints: true), isNull);
      }
    });

    test('hidden bonuses and products branches fall back to purchases', () {
      expect(hiddenBranchFallback(0, showPoints: false), isNull);
      expect(hiddenBranchFallback(1, showPoints: false), isNull);
      expect(hiddenBranchFallback(2, showPoints: false), isNull);
      expect(hiddenBranchFallback(3, showPoints: false), isNull);
      expect(hiddenBranchFallback(4, showPoints: false), purchasesBranchIndex);
      expect(hiddenBranchFallback(5, showPoints: false), purchasesBranchIndex);
      expect(hiddenBranchFallback(6, showPoints: false), isNull);
    });
  });
}
