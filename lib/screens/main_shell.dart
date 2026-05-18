import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_theme.dart';
import '../providers/providers.dart';

class MainShell extends ConsumerWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location == '/') return 0;
    if (location == '/dashboard') return 1;
    if (location == '/wallet') return 2;
    if (location == '/admin') return 3;
    if (location == '/admin/reviews') return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = _currentIndex(context);
    final isAdmin = ref.watch(isAdminProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 800;

        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                // Premium Sidebar
                Container(
                  width: 80,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceDark,
                    border: Border(
                      right: BorderSide(color: Colors.white.withOpacity(0.04)),
                    ),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 24),
                      // Logo
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: AppTheme.tealGradient,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: AppTheme.glowShadow,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset(
                            'assets/images/app_icon.png',
                            width: 48,
                            height: 48,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      _DesktopNavItem(
                        icon: Icons.explore_rounded,
                        label: 'Keşfet',
                        isSelected: index == 0,
                        onTap: () => context.go('/'),
                      ),
                      _DesktopNavItem(
                        icon: Icons.dashboard_rounded,
                        label: 'Panel',
                        isSelected: index == 1,
                        onTap: () => context.go('/dashboard'),
                      ),
                      _DesktopNavItem(
                        icon: Icons.account_balance_wallet_rounded,
                        label: 'Cüzdan',
                        isSelected: index == 2,
                        onTap: () => context.go('/wallet'),
                      ),
                      if (isAdmin)
                        _DesktopNavItem(
                          icon: Icons.admin_panel_settings_rounded,
                          label: 'Çekim',
                          isSelected: index == 3,
                          onTap: () => context.go('/admin'),
                        ),
                      if (isAdmin)
                        _DesktopNavItem(
                          icon: Icons.rate_review_rounded,
                          label: 'Yorum',
                          isSelected: index == 4,
                          onTap: () => context.go('/admin/reviews'),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Stack(
                        children: [
                          child,
                          if (index == 0 || index == 1)
                            Positioned(
                              bottom: 32,
                              right: 32,
                              child: _buildFAB(context),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: child,
          bottomNavigationBar: ClipRRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceDark.withOpacity(0.85),
                  border: Border(
                    top: BorderSide(color: Colors.white.withOpacity(0.04)),
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _NavItem(
                          icon: Icons.explore_rounded,
                          label: 'Keşfet',
                          isSelected: index == 0,
                          onTap: () => context.go('/'),
                        ),
                        _NavItem(
                          icon: Icons.dashboard_rounded,
                          label: 'Panel',
                          isSelected: index == 1,
                          onTap: () => context.go('/dashboard'),
                        ),
                        _NavItem(
                          icon: Icons.account_balance_wallet_rounded,
                          label: 'Cüzdan',
                          isSelected: index == 2,
                          onTap: () => context.go('/wallet'),
                        ),
                        if (isAdmin)
                          _NavItem(
                            icon: Icons.admin_panel_settings_rounded,
                            label: 'Çekim',
                            isSelected: index == 3,
                            onTap: () => context.go('/admin'),
                          ),
                        if (isAdmin)
                          _NavItem(
                            icon: Icons.rate_review_rounded,
                            label: 'Yorum',
                            isSelected: index == 4,
                            onTap: () => context.go('/admin/reviews'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          floatingActionButton:
              (index == 0 || index == 1) ? _buildFAB(context) : null,
        );
      },
    );
  }

  Widget _buildFAB(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.tealGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppTheme.glowShadow,
      ),
      child: FloatingActionButton.extended(
        onPressed: () => context.push('/create-listing'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        icon: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
        label: const Text(
          'İlan Ver',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class _DesktopNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _DesktopNavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 64,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.accentTeal.withOpacity(0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: isSelected ? AppTheme.accentTeal : AppTheme.textMuted,
                size: 24,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? AppTheme.accentTeal : AppTheme.textMuted,
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accentTeal.withOpacity(0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: isSelected ? 24 : 0,
              height: 3,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                gradient: isSelected ? AppTheme.tealGradient : null,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Icon(
              icon,
              color: isSelected ? AppTheme.accentTeal : AppTheme.textMuted,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AppTheme.accentTeal : AppTheme.textMuted,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
