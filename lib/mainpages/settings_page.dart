import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../global_data.dart';
import '../providers/user_profile_provider.dart';
import '../providers/providers.dart';
import '../widgets/custom_nav_bar.dart';
import 'connection_status_page.dart';
import 'edit_profile_page.dart';
import 'sport_settings_page.dart';
import 'team_management_page.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);

    return Scaffold(
      backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
      appBar: AppBar(
        title: Text(
          'Settings',
          style: TextStyle(
            fontSize: 20.sp.clamp(20, 24),
            fontWeight: FontWeight.bold,
            color: AppColors.gray1,
          ),
        ),
        backgroundColor: kIsWeb ? Colors.transparent : AppColors.pageBackground,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.gray1),
      ),
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // ── Main scrollable content ──────────────────────────────
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: kIsWeb
                      ? MediaQuery.of(context).size.width * 0.5
                      : double.infinity,
                ),
                child: ListView(
                  padding: const EdgeInsets.only(top: 8, bottom: 100),
                  children: [
                    // ── Profile header card ────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Card(
                        elevation: 0,
                        color: AppColors.gray3,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 32,
                                backgroundColor: AppColors.gray3,
                                backgroundImage: profile.profileImageUrl != null &&
                                        profile.profileImageUrl!.isNotEmpty
                                    ? NetworkImage(profile.profileImageUrl!)
                                    : null,
                                child: profile.profileImageUrl == null ||
                                        profile.profileImageUrl!.isEmpty
                                    ? const Icon(Icons.person,
                                        size: 32, color: AppColors.gray2)
                                    : null,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profile.isLoading
                                          ? 'Loading…'
                                          : (profile.fullName.isNotEmpty
                                              ? profile.fullName
                                              : 'No name'),
                                      style: TextStyle(
                                        fontSize: 17.sp.clamp(16, 20),
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.gray1,
                                      ),
                                    ),
                                    if (profile.userType.isNotEmpty)
                                      Text(
                                        profile.userType,
                                        style: TextStyle(
                                          fontSize: 13.sp.clamp(12, 16),
                                          color: AppColors.gray2,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // ── ACCOUNT section ────────────────────────────────
                    const _SettingsSectionHeader(label: 'ACCOUNT'),
                    _SettingsTile(
                      icon: Icons.person_outline,
                      label: 'Edit Profile',
                      onTap: () async {
                        final result = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const EditProfilePage()),
                        );
                        if (result == true && context.mounted) {
                          Navigator.of(context).pop(true);
                        }
                      },
                    ),
                    _SettingsTile(
                      icon: Icons.sports_soccer,
                      label: 'Sport Settings',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SportSettingsPage()),
                      ),
                    ),
                    if (profile.canManageTeam)
                      _SettingsTile(
                        icon: Icons.people_outline,
                        label: profile.userType.toLowerCase() == 'team'
                            ? 'Team Management'
                            : 'User Management',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const TeamManagementPage()),
                        ),
                      ),

                    // ── DEVICE section (mobile only) ───────────────────
                    if (!kIsWeb) ...[
                      const _SettingsSectionHeader(label: 'DEVICE'),
                      _SettingsTile(
                        icon: Icons.bluetooth,
                        label: 'Connections',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ConnectionStatusPage()),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // ── Nav bar overlay ────────────────────────────────────────
            Positioned(
              left: kIsWeb ? 0 : 24,
              top: kIsWeb ? 0 : null,
              bottom: kIsWeb ? 0 : 10,
              right: kIsWeb ? null : 24,
              child: CustomNavBar(selectedIndex: 5),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section header ──────────────────────────────────────────────────────────────

class _SettingsSectionHeader extends StatelessWidget {
  final String label;
  const _SettingsSectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.sp.clamp(11, 14),
          fontWeight: FontWeight.w700,
          color: AppColors.gray2,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

// ── Settings tile ───────────────────────────────────────────────────────────────

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
          leading: Icon(icon, color: AppColors.primary2, size: 24),
          title: Text(
            label,
            style: TextStyle(
              fontSize: 16.sp.clamp(15, 18),
              fontWeight: FontWeight.w500,
              color: AppColors.gray1,
            ),
          ),
          trailing: const Icon(Icons.chevron_right, color: AppColors.gray2),
          onTap: onTap,
        ),
        const Divider(height: 1, indent: 60, endIndent: 16),
      ],
    );
  }
}
