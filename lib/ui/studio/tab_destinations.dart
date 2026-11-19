import 'package:flutter/widgets.dart';
import '../../core/models/app_settings.dart';

/// Provided above Navigator so a shortcut on a pushed native detail can select
/// the real School tab (including when that tab is hidden from the bottom bar).
class TabDestinations extends InheritedWidget {
  final ValueChanged<NavTabId> open;
  const TabDestinations({super.key, required this.open, required super.child});
  static ValueChanged<NavTabId>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabDestinations>()?.open;
  @override
  bool updateShouldNotify(TabDestinations oldWidget) => open != oldWidget.open;
}
