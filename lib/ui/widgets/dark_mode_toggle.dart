// filepath: lib/ui/widgets/dark_mode_toggle.dart
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../services/theme_service.dart';

/// Dark mode toggle button between slider and always on top toggle
class DarkModeToggle extends StatelessWidget {
  const DarkModeToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeService>(
      builder: (context, themeService, _) {
        final isDark = themeService.isDarkMode;
        final icon = isDark ? LucideIcons.sun : LucideIcons.moon;
        final tooltip = isDark ? 'Switch to light mode' : 'Switch to dark mode';
        return IconButton(
          icon: Icon(icon, color: Colors.white70, size: 18),
          tooltip: tooltip,
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(),
          splashRadius: 18,
          onPressed: () => themeService.toggleTheme(),
        );
      },
    );
  }
}
