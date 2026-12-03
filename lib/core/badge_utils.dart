import 'package:flutter/material.dart';
import '../core/theme.dart';

class FootstepBadge {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Color color;
  final List<Color> gradientColors;
  final bool Function(int steps, double goal) checkEarned;

  const FootstepBadge({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.gradientColors,
    required this.checkEarned,
  });
}

class BadgeUtils {
  static final List<FootstepBadge> footstepBadges = [
    FootstepBadge(
      id: 'first_steps',
      name: 'First Stride',
      description: 'Reach 500 steps in a single day.',
      icon: Icons.directions_walk_rounded,
      color: AppColors.primaryBlue,
      gradientColors: const [Color(0xFF006097), Color(0xFF0EA5E9)],
      checkEarned: (steps, goal) => steps >= 500,
    ),
    FootstepBadge(
      id: 'brisk_walker',
      name: 'Momentum 1K',
      description: 'Complete 1,000 steps in a single day.',
      icon: Icons.bolt_rounded,
      color: const Color(0xFF0D9488),
      gradientColors: const [Color(0xFF0F766E), Color(0xFF14B8A6)],
      checkEarned: (steps, goal) => steps >= 1000,
    ),
    FootstepBadge(
      id: 'active_mover',
      name: 'Active Mover',
      description: 'Walk 3,000 steps in a single day.',
      icon: Icons.directions_run_rounded,
      color: const Color(0xFF2563EB),
      gradientColors: const [Color(0xFF1D4ED8), Color(0xFF3B82F6)],
      checkEarned: (steps, goal) => steps >= 3000,
    ),
    FootstepBadge(
      id: 'halfway_hero',
      name: '5K Finisher',
      description: 'Hit 5,000 steps in a single day.',
      icon: Icons.local_fire_department_rounded,
      color: const Color(0xFFD97706),
      gradientColors: const [Color(0xFFB45309), Color(0xFFF59E0B)],
      checkEarned: (steps, goal) => steps >= 5000,
    ),
    FootstepBadge(
      id: 'goal_achiever',
      name: 'Goal Crusher',
      description: 'Meet your daily step goal in a single day.',
      icon: Icons.flag_rounded,
      color: const Color(0xFF16A34A),
      gradientColors: const [Color(0xFF15803D), Color(0xFF22C55E)],
      checkEarned: (steps, goal) => goal > 0 && steps >= goal,
    ),
    FootstepBadge(
      id: 'champion_10k',
      name: '10K Champion',
      description: 'Reach 10,000 steps in a single day.',
      icon: Icons.emoji_events_rounded,
      color: const Color(0xFF7C3AED),
      gradientColors: const [Color(0xFF6D28D9), Color(0xFF8B5CF6)],
      checkEarned: (steps, goal) => steps >= 10000,
    ),
  ];
}
