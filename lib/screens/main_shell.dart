import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/app_theme.dart';

class MainShell extends StatelessWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location == '/') return 0;
    if (location == '/dashboard') return 1;
    if (location == '/wallet') return 2;
    if (location == '/profile') return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final index = _currentIndex(context);
    
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 800;
        
        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  backgroundColor: AppTheme.surfaceDark,
                  selectedIndex: index,
                  onDestinationSelected: (i) {
                    if (i == 0) context.go('/');
                    if (i == 1) context.go('/dashboard');
                    if (i == 2) context.go('/wallet');
                    if (i == 3) context.go('/profile');
                  },
                  selectedIconTheme: const IconThemeData(color: AppTheme.accentTeal),
                  unselectedIconTheme: const IconThemeData(color: AppTheme.textMuted),
                  selectedLabelTextStyle: const TextStyle(color: AppTheme.accentTeal, fontWeight: FontWeight.bold),
                  unselectedLabelTextStyle: const TextStyle(color: AppTheme.textMuted),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.explore_rounded),
                      label: Text('Keşfet'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.dashboard_rounded),
                      label: Text('Panel'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.account_balance_wallet_rounded),
                      label: Text('Cüzdan'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.person_rounded),
                      label: Text('Profil'),
                    ),
                  ],
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: AppTheme.primaryGradient,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.rate_review_rounded, color: Colors.white),
                    ),
                  ),
                ),
                VerticalDivider(thickness: 1, width: 1, color: Colors.white.withOpacity(0.06)),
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
                              child: FloatingActionButton.extended(
                                onPressed: () => context.push('/create-listing'),
                                backgroundColor: AppTheme.accentTeal,
                                icon: const Icon(Icons.add_rounded, color: AppTheme.primaryDark, size: 24),
                                label: const Text('İlan Ver', style: TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.bold)),
                              ),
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
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: AppTheme.surfaceDark,
              border: Border(
                top: BorderSide(
                  color: Colors.white.withOpacity(0.06),
                ),
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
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
                    _NavItem(
                      icon: Icons.person_rounded,
                      label: 'Profil',
                      isSelected: index == 3,
                      onTap: () => context.go('/profile'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          floatingActionButton: (index == 0 || index == 1)
              ? FloatingActionButton.extended(
                  onPressed: () => context.push('/create-listing'),
                  backgroundColor: AppTheme.accentTeal,
                  icon: const Icon(Icons.add_rounded, color: AppTheme.primaryDark, size: 24),
                  label: const Text('İlan Ver', style: TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.bold)),
                )
              : null,
        );
      },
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
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accentTeal.withOpacity(0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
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
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
