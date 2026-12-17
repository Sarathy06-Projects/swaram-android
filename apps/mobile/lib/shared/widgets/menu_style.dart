import 'package:flutter/material.dart';
import '../../core/theme/svaram_theme.dart';
import 'svaram_bottom_nav.dart';

const menuInk = Color(0xff14151a);
const menuBackground = Color(0xfff5f7fc);
const menuMuted = Color(0xff4b5063);
const menuLine = Color(0xffe2e6f0);
const menuBlue = Color(0xff0450d8);

enum MenuTone {
  blue(0xffdcebff, 0xff0f295c),
  gold(0xfffef0c7, 0xff4a2e00),
  purple(0xffeae2fd, 0xff2b1957),
  green(0xffdcfce7, 0xff114025),
  gray(0xffe8ecf6, 0xff4b5063);

  const MenuTone(this._background,this._foreground);
  final int _background,_foreground;
  Color get background=>Color(_background);
  Color get foreground=>Color(_foreground);
}

extension MenuColors on BuildContext {
  bool get menuDark => Theme.of(this).brightness == Brightness.dark;
  Color get ink => menuDark ? SvaramTheme.darkTextPrimary : menuInk;
  Color get muted => menuDark ? const Color(0xffb9c1d1) : menuMuted;
  Color get surface => menuDark ? SvaramTheme.darkSurface : Colors.white;
  Color get subtle =>
      menuDark ? SvaramTheme.darkSurfaceElevated : const Color(0xfff0f3fa);
  Color get line => menuDark ? SvaramTheme.darkBorder : menuLine;
  Color get action => menuDark ? SvaramTheme.skyBorder : menuBlue;
}

TextStyle menuText(double size, FontWeight weight,
        {Color? color, String family = 'PlusJakartaSans', double? height}) =>
    TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
      height: height ??
          (size <= 12
              ? 16 / 12
              : size <= 14
                  ? 20 / 14
                  : 1.35),
      letterSpacing: 0,
      color: color,
    );

class MenuScaffold extends StatelessWidget {
  const MenuScaffold(
      {super.key, required this.tab, required this.body, this.action});
  final SvaramNavTab tab;
  final Widget body;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final inset = width < 360 ? 12.0 : 20.0;
    final gap = width > 640 ? (width - 640) / 2 + inset : inset;
    return SvaramAmbientScaffold(
      backgroundColor:
          context.menuDark ? SvaramTheme.darkBackground : menuBackground,
      appBar: AppBar(
        toolbarHeight: 60,
        automaticallyImplyLeading: false,
        centerTitle: false,
        titleSpacing: gap,
        title: Text(tab.label),
        titleTextStyle: menuText(24, FontWeight.w700,
            family: 'DMSans', color: context.ink, height: 1.25),
        actions: action == null
            ? null
            : [Padding(padding: EdgeInsets.only(right: gap), child: action!)],
      ),
      body: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  child: body))),
      bottomNavigationBar: SvaramBottomNav(currentTab: tab),
    );
  }
}

class MenuBadge extends StatelessWidget {
  const MenuBadge(this.label,
      {super.key, this.tone = MenuTone.gray, this.pad = 8, this.white = false});
  final String label;
  final MenuTone tone;
  final double pad;
  final bool white;
  @override
  Widget build(BuildContext context) => Container(
      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 4),
      decoration: BoxDecoration(
          color: white ? Colors.white : tone.background,
          borderRadius: BorderRadius.circular(99)),
      child: Text(label,
          style: menuText(12, FontWeight.w600, color: tone.foreground)));
}

class MenuIcon extends StatelessWidget {
  const MenuIcon(this.icon, this.tone,
      {super.key, this.size = 40, this.white = false});
  final IconData icon;
  final MenuTone tone;
  final double size;
  final bool white;
  @override
  Widget build(BuildContext context) => CircleAvatar(
      radius: size / 2,
      backgroundColor: white ? Colors.white : tone.background,
      child: Icon(icon, size: size / 2, color: tone.foreground));
}

class MenuCard extends StatelessWidget {
  const MenuCard(
      {super.key,
      required this.child,
      this.color,
      this.radius = 24,
      this.highlight = false,
      this.padding = 20});
  final Widget child;
  final Color? color;
  final double radius, padding;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
          color: color ?? context.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
              color: highlight ? context.action : context.line,
              width: highlight ? 2 : 1)),
      child: child);
}

ButtonStyle menuButton(BuildContext context, {bool white = false}) =>
    FilledButton.styleFrom(
        backgroundColor: white || context.menuDark ? Colors.white : menuInk,
        foregroundColor: white
            ? MenuTone.purple.foreground
            : context.menuDark
                ? menuInk
                : Colors.white,
        minimumSize: const Size.fromHeight(50),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
        shape: const StadiumBorder(),
        textStyle: menuText(14, FontWeight.w700));
