// Copyright (c) 2025 Kivo Motion Team.
// All rights reserved.
//
// This file is part of the Kivo Motion project.  
// Unauthorized copying of this file, via any medium is strictly prohibited.  
// Proprietary and confidential.
//
// Written by Emmanuel Despi, 2025.
// Change Log - 
// 2025-15-05 Initial Project Creation

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../mainpages/insights_page.dart';
import '../mainpages/home_page.dart';
import '../providers/providers.dart';
import '../admin/admin_home_page.dart';
import '../mainpages/vbt_page.dart';
import '../mainpages/testing_page.dart';
import '../global_data.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'kivo_logo.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../admin/admin_users_page.dart';
import '../admin/admin_devices_page.dart';
import '../admin/admin_sessions_page.dart';
import '../admin/admin_organizations_page.dart';
import '../mainpages/edit_profile_page.dart';
import '../mainpages/connection_status_page.dart';
import '../mainpages/sport_settings_page.dart';
import '../mainpages/team_management_page.dart';
import '../mainpages/live_data_page.dart';

// =====================
// MAIN NAV BAR (USER)
// =====================

class CustomNavBar extends ConsumerWidget {
  final int selectedIndex;
  final double iconSize;

  CustomNavBar({
    Key? key,
    required this.selectedIndex,
    double? iconSize,
  })  : iconSize = iconSize ?? 16,
        super(key: key);

  void _onItemTapped(BuildContext context, WidgetRef ref, int index) {
    if (index == selectedIndex) return;

    Widget page;
    if (index == 2) {
      page = const HomePage();
    } else {
      switch (index) {
        case 0:
          page = const InsightsPage();
          break;
        case 1:
          page = const TestingPage();
          break;
        case 3:
          page = const LiveDataPage();
          break;
        case 4:
          page = const VbtPage();
          break;
        default:
          return;
      }
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  Color getIconColor(int index) =>
      selectedIndex == index ? AppColors.primary2 : const Color.fromARGB(255, 0, 0, 0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
        final bool isMobile = !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

        // Web (browser): left-side vertical nav with hover expansion
        if (kIsWeb) {
          return _WebVerticalNavBar(
            selectedIndex: selectedIndex,
            onItemTapped: (i) => _onItemTapped(context, ref, i),
            iconSize: iconSize,
          );
        }

        // Mobile portrait: floating bottom pill nav
        if (!isMobile || isLandscape) return const SizedBox.shrink();
        return wirePanel(
          margin: EdgeInsets.only(bottom: 10),
          height: MediaQuery.of(context).size.height * 0.070,
          color: AppColors.gray2,
          border: Border.all(color: AppColors.gray3, width: 1),
          borderRadius: const BorderRadius.all(Radius.circular(22)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _NavBarIcon(
                svgAsset: 'assets/images/activity.svg',
                selected: selectedIndex == 0,
                onTap: () => _onItemTapped(context, ref, 0),
                tooltip: 'Insights',
              ),
              _NavBarIcon(
                svgAsset: 'assets/images/test.svg',
                selected: selectedIndex == 1,
                onTap: () => _onItemTapped(context, ref, 1),
                tooltip: 'Test',
              ),
              _NavBarIcon(
                svgAsset: 'assets/images/home.svg',
                selected: selectedIndex == 2,
                onTap: () => _onItemTapped(context, ref, 2),
                tooltip: 'Home',
              ),
              _NavBarIcon(
                svgAsset: 'assets/images/live.svg',
                selected: selectedIndex == 3,
                onTap: () => _onItemTapped(context, ref, 3),
                tooltip: 'Live Data',
              ),
              _NavBarIcon(
                svgAsset: 'assets/images/gym.svg',
                selected: selectedIndex == 4,
                onTap: () => _onItemTapped(context, ref, 4),
                tooltip: 'VBT',
              ),
            ],
          ),
        );
      },
    );
  }
}

// --- Simplified _NavBarIcon ---
class _NavBarIcon extends StatefulWidget {
  final String svgAsset;
  final bool selected;
  final VoidCallback onTap;
  final String tooltip;
  const _NavBarIcon({Key? key, required this.svgAsset, required this.selected, required this.onTap, required this.tooltip}) : super(key: key);

  @override
  State<_NavBarIcon> createState() => _NavBarIconState();
}

class _NavBarIconState extends State<_NavBarIcon> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), lowerBound: 1.0, upperBound: 1.3);
  }

  @override
  void didUpdateWidget(covariant _NavBarIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _controller.forward(from: 1.0).then((_) => _controller.reverse());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.selected ? AppColors.cyan : AppColors.card;
    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        onTap: widget.onTap,
        child: ScaleTransition(
          scale: _controller,
          child: Container(
            padding: const EdgeInsets.all(6),
            width: 70,
            height: 70,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
            SvgPicture.asset(
              widget.svgAsset,
              color: color,
            ),
            
          ])
          ),
        ),
      ),
    );
  }
}

// --- Web vertical nav bar with hover expansion ---
class _WebVerticalNavBar extends ConsumerStatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;
  final double iconSize;
  const _WebVerticalNavBar({required this.selectedIndex, required this.onItemTapped, required this.iconSize});

  @override
  ConsumerState<_WebVerticalNavBar> createState() => _WebVerticalNavBarState();
}

class _WebVerticalNavBarState extends ConsumerState<_WebVerticalNavBar> {
  bool _expanded = false;
  bool _settingsOpen = false;

  @override
  void initState() {
    super.initState();
    _settingsOpen = widget.selectedIndex == 5;
  }

  final items = const [
    {'svg': 'assets/images/activity.svg', 'label': 'Insights'},
    {'svg': 'assets/images/test.svg', 'label': 'Test'},
    {'svg': 'assets/images/home.svg', 'label': 'Home'},
    {'svg': 'assets/images/live.svg', 'label': 'Live Data'},
    {'svg': 'assets/images/gym.svg', 'label': 'VBT'},
  ];

  List<Map<String, dynamic>> _settingsItems(String userType, String permissionLevel) {
    final base = <Map<String, dynamic>>[
      {'icon': Icons.edit, 'label': 'Edit Profile', 'builder': (BuildContext ctx) => const EditProfilePage()},
      {'icon': Icons.bluetooth, 'label': 'Connections', 'builder': (BuildContext ctx) => const ConnectionStatusPage()},
      {'icon': Icons.sports_soccer, 'label': 'Sport Settings', 'builder': (BuildContext ctx) => const SportSettingsPage()},
    ];
    if (permissionLevel == 'Tier Two' && (userType == 'Coach' || userType == 'Team')) {
      base.add({
        'icon': Icons.person_2_outlined,
        'label': userType == 'Team' ? 'Team Management' : 'User Management',
        'builder': (BuildContext ctx) => const TeamManagementPage(),
      });
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final settingsItems = _settingsItems(profile.userType, profile.permissionLevel);
    final width = _expanded ? 230.0 : 70.0;
    return Align(
      alignment: Alignment.centerLeft,
      child: MouseRegion(
        onEnter: (_) => setState(() => _expanded = true),
        onExit: (_) => setState(() {
          _expanded = false;
          _settingsOpen = false;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: width,
          height: MediaQuery.of(context).size.height,
          decoration: BoxDecoration(
            color: AppColors.gray1,
            boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(2, 0))],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              KivoLogoWhite(),
              const SizedBox(height: 32),
              // ── Main nav items ──────────────────────────────────────────
              for (int i = 0; i < items.length; i++)
                _WebNavBarIcon(
                  svgAsset: items[i]['svg'] as String,
                  label: items[i]['label'] as String,
                  selected: widget.selectedIndex == i,
                  expanded: _expanded,
                  iconSize: widget.iconSize,
                  onTap: () => widget.onItemTapped(i),
                ),
              // ── Settings toggle ─────────────────────────────────────────
              _WebNavBarIconMaterial(
                icon: Icons.settings_outlined,
                label: 'Settings',
                selected: _settingsOpen || widget.selectedIndex == 5,
                expanded: _expanded,
                trailing: _expanded
                    ? Icon(
                        _settingsOpen ? Icons.expand_less : Icons.expand_more,
                        color: AppColors.white,
                        size: 20,
                      )
                    : null,
                onTap: () => setState(() => _settingsOpen = !_settingsOpen),
              ),
              // ── Settings sub-items (dropdown) ───────────────────────────
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: _settingsOpen
                    ? Column(
                        children: settingsItems.map((item) {
                          return _WebNavBarIconMaterial(
                            icon: item['icon'] as IconData,
                            label: item['label'] as String,
                            selected: false,
                            expanded: _expanded,
                            indented: true,
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: item['builder'] as Widget Function(BuildContext),
                                ),
                              );
                            },
                          );
                        }).toList(),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WebNavBarIcon extends StatelessWidget {
  final String svgAsset;
  final String label;
  final bool selected;
  final bool expanded;
  final double iconSize;
  final VoidCallback onTap;
  const _WebNavBarIcon({required this.svgAsset, required this.label, required this.selected, required this.expanded, required this.iconSize, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.info.withOpacity(0.15) : Colors.transparent;
    final fg = selected ? AppColors.primary : AppColors.white;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ClipRect(
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            padding: EdgeInsets.all(8),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                SvgPicture.asset(
                  svgAsset,
                  color: fg,
                  width: 26,
                  height: 26,
                ),
                if (expanded)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        label,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 18),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Generic icon-based nav item (used for Settings row and its sub-items).
class _WebNavBarIconMaterial extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool expanded;
  final bool indented;
  final Widget? trailing;
  final VoidCallback onTap;

  const _WebNavBarIconMaterial({
    required this.icon,
    required this.label,
    required this.selected,
    required this.expanded,
    required this.onTap,
    this.indented = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.info.withOpacity(0.15) : Colors.transparent;
    final fg = selected ? AppColors.primary : AppColors.white;
    final leftPad = indented ? 16.0 : 0.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ClipRect(
          child: Container(
            margin: EdgeInsets.only(
                top: 6, bottom: 6, left: 4 + leftPad, right: 4),
            padding: const EdgeInsets.all(8),
            decoration:
                BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment:
                  expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Icon(icon, color: indented ? AppColors.gray3 : fg, size: indented ? 20 : 26),
                if (expanded) ...[
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: indented ? AppColors.gray3 : fg,
                          fontWeight: FontWeight.w600,
                          fontSize: indented ? 15 : 18,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =====================
// ADMIN NAV BAR (ADMIN)
// =====================

class AdminCustomNavBar extends StatelessWidget {
  final int selectedIndex;
  final double iconSize;
  AdminCustomNavBar({Key? key, required this.selectedIndex, double? iconSize})
      : iconSize = iconSize ?? 16,
        super(key: key);

  void _onItemTapped(BuildContext context, int index) async {
    if (index == selectedIndex) return;
    Widget page;
    switch (index) {
      case 0:
        page = const AdminHomePage();
        break;
      case 1:
        page = const AdminUsersPage();
        break;
      case 2:
        page = const AdminDevicesPage();
        break;
      case 3:
        page = const AdminSessionsPage();
        break;
      case 4:
        page = const AdminOrganizationsPage();
        break;
      default:
        return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
        final bool isMobile = !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

        // Web (browser): left-side vertical nav with hover expansion
        if (kIsWeb) {
          return _AdminWebVerticalNavBar(
            selectedIndex: selectedIndex,
            onItemTapped: (i) => _onItemTapped(context, i),
            iconSize: iconSize,
          );
        }

        // Mobile portrait: floating bottom pill nav
        if (!isMobile || isLandscape) return const SizedBox.shrink();
        return wirePanel(
          margin: EdgeInsets.only(bottom: 10),
          height: MediaQuery.of(context).size.height * 0.069,
          color: AppColors.border,
          border: Border.all(color: AppColors.gray3, width: 1),
          borderRadius: const BorderRadius.all(Radius.circular(22)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _AdminNavBarIcon(
                icon: Icons.bar_chart_outlined,
                selected: selectedIndex == 0,
                onTap: () => _onItemTapped(context, 0),
                tooltip: 'Overview',
              ),
              _AdminNavBarIcon(
                icon: Icons.people,
                selected: selectedIndex == 1,
                onTap: () => _onItemTapped(context, 1),
                tooltip: 'Users',
              ),
              _AdminNavBarIcon(
                icon: Icons.phone_android,
                selected: selectedIndex == 2,
                onTap: () => _onItemTapped(context, 2),
                tooltip: 'Devices',
              ),
              _AdminNavBarIcon(
                icon: Icons.calendar_today,
                selected: selectedIndex == 3,
                onTap: () => _onItemTapped(context, 3),
                tooltip: 'Sessions',
              ),
              _AdminNavBarIcon(
                icon: Icons.business,
                selected: selectedIndex == 4,
                onTap: () => _onItemTapped(context, 4),
                tooltip: 'Organizations',
              ),
            ],
          ),
        );
      },
    );
  }
}

// --- Simplified _NavBarIcon ---
class _AdminNavBarIcon extends StatefulWidget {
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final String tooltip;
  const _AdminNavBarIcon({Key? key, required this.icon, required this.selected, required this.onTap, required this.tooltip}) : super(key: key);

  @override
  State<_AdminNavBarIcon> createState() => _AdminNavBarIconState();
}

class _AdminNavBarIconState extends State<_AdminNavBarIcon> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), lowerBound: 1.0, upperBound: 1.3);
  }

  @override
  void didUpdateWidget(covariant _AdminNavBarIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) {
      _controller.forward(from: 1.0).then((_) => _controller.reverse());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.selected ? AppColors.pink : AppColors.card;
    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        onTap: widget.selected ? null : widget.onTap,
        child: ScaleTransition(
          scale: _controller,
          child: Container(
            padding: const EdgeInsets.all(6),
            child: Icon(widget.icon, color: color, size: 26),
          ),
        ),
      ),
    );
  }
}

class _AdminWebVerticalNavBar extends ConsumerStatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemTapped;
  final double iconSize;
  const _AdminWebVerticalNavBar({required this.selectedIndex, required this.onItemTapped, required this.iconSize});

  @override
  ConsumerState<_AdminWebVerticalNavBar> createState() => _AdminWebVerticalNavBarState();
}

class _AdminWebVerticalNavBarState extends ConsumerState<_AdminWebVerticalNavBar> {
  bool _expanded = false;
  bool _settingsOpen = false;

  @override
  void initState() {
    super.initState();
    _settingsOpen = widget.selectedIndex == 5;
  }

  final items = const [
    {'icon': Icons.bar_chart_outlined, 'label': 'Overview'},
    {'icon': Icons.people, 'label': 'Users'},
    {'icon': Icons.phone_android, 'label': 'Devices'},
    {'icon': Icons.calendar_today, 'label': 'Sessions'},
    {'icon': Icons.business, 'label': 'Organizations'},
  ];

  List<Map<String, dynamic>> _settingsItems(String userType, String permissionLevel) {
    final base = <Map<String, dynamic>>[
      {'icon': Icons.edit, 'label': 'Edit Profile', 'builder': (BuildContext ctx) => const EditProfilePage()},
      {'icon': Icons.bluetooth, 'label': 'Connections', 'builder': (BuildContext ctx) => const ConnectionStatusPage()},
      {'icon': Icons.sports_soccer, 'label': 'Sport Settings', 'builder': (BuildContext ctx) => const SportSettingsPage()},
    ];
    if (permissionLevel == 'Tier One' &&
        (userType == 'Coach' || userType == 'Team')) {
      base.add({
        'icon': Icons.person_2_outlined,
        'label': userType == 'Team' ? 'Team Management' : 'User Management',
        'builder': (BuildContext ctx) => const TeamManagementPage(),
      });
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final settingsItems = _settingsItems(profile.userType, profile.permissionLevel);
    final width = _expanded ? 230.0 : 70.0;
    return Align(
      alignment: Alignment.centerLeft,
      child: MouseRegion(
        onEnter: (_) => setState(() => _expanded = true),
        onExit: (_) => setState(() {
          _expanded = false;
          _settingsOpen = false;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: width,
          height: MediaQuery.of(context).size.height,
          decoration: BoxDecoration(
            color: AppColors.gray1,
            boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(2, 0))],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              KivoLogoWhite(),
              const SizedBox(height: 32),
              for (int i = 0; i < items.length; i++)
                _AdminWebNavBarIcon(
                  icon: items[i]['icon'] as IconData,
                  label: items[i]['label'] as String,
                  selected: widget.selectedIndex == i,
                  expanded: _expanded,
                  iconSize: widget.iconSize,
                  onTap: () => widget.onItemTapped(i),
                ),
              // ── Settings toggle ───────────────────────────────────────
              _WebNavBarIconMaterial(
                icon: Icons.settings_outlined,
                label: 'Settings',
                selected: _settingsOpen || widget.selectedIndex == 5,
                expanded: _expanded,
                trailing: _expanded
                    ? Icon(
                        _settingsOpen ? Icons.expand_less : Icons.expand_more,
                        color: AppColors.white,
                        size: 20,
                      )
                    : null,
                onTap: () => setState(() => _settingsOpen = !_settingsOpen),
              ),
              // ── Settings sub-items (dropdown) ─────────────────────────
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: _settingsOpen
                    ? Column(
                        children: settingsItems.map((item) {
                          return _WebNavBarIconMaterial(
                            icon: item['icon'] as IconData,
                            label: item['label'] as String,
                            selected: false,
                            expanded: _expanded,
                            indented: true,
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: item['builder'] as Widget Function(BuildContext),
                                ),
                              );
                            },
                          );
                        }).toList(),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminWebNavBarIcon extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool expanded;
  final double iconSize;
  final VoidCallback onTap;
  const _AdminWebNavBarIcon({required this.icon, required this.label, required this.selected, required this.expanded, required this.iconSize, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = selected ? AppColors.info.withOpacity(0.15) : Colors.transparent;
    final fg = selected ? AppColors.primary2 : AppColors.white;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: selected ? null : onTap,
        child: ClipRect(
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            padding: EdgeInsets.all(8),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: Row(
              mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Icon(icon, color: fg, size: 26),
                if (expanded)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        label,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 18),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

