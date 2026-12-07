/// Modal bottom sheet "About Lunera" ([AboutLuneraSheet]) displaying
/// version metadata, Deep Twilight Lavender brand philosophy, core architecture
/// principles, medical disclaimer, and open-source links.
library;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n.dart';
import '../theme.dart';
import '../update_checker.dart';
import 'app_changelog.dart';

/// Displays the About Lunera modal sheet with Deep Twilight Lavender branding,
/// design pillars, core architecture principles, medical disclaimer, and source links.
void showAboutLuneraSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const AboutLuneraSheet(),
  );
}

class AboutLuneraSheet extends StatelessWidget {
  const AboutLuneraSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: tokens.background,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: tokens.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 32,
                offset: const Offset(0, -8),
              ),
            ],
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.textSecondary.withValues(alpha: 0.32),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),

              // Title Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.info,
                      size: 20,
                      color: tokens.brandLavender,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr('About {0}', [appName]),
                        style: display(
                          20,
                          color: tokens.textPrimary,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        LucideIcons.x,
                        size: 20,
                        color: tokens.textSecondary,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: tr('Close'),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: tokens.border),

              // Scrollable Body
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 22,
                  ),
                  children: [
                    // Brand Header Showcase
                    Center(
                      child: Column(
                        children: [
                          Container(
                            width: 88,
                            height: 88,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  tokens.elevatedSurface,
                                  tokens.surface,
                                ],
                              ),
                              border: Border.all(
                                color: tokens.textPrimary.withValues(alpha: 0.14),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.42),
                                  blurRadius: 24,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: const Center(
                              child: MoonLogo(size: 62),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Image.asset(
                            'assets/images/lunera_wordmark.png',
                            height: 34,
                            fit: BoxFit.contain,
                            color: tokens.textPrimary,
                            colorBlendMode: BlendMode.srcIn,
                            semanticLabel: appName,
                            errorBuilder: (_, __, ___) => Text(
                              appName,
                              style: wordmark(28, color: tokens.textPrimary),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: tokens.border),
                            ),
                            child: Text(
                              'v${UpdateCheckerService.currentVersion} • ${tr('Deep Twilight Lavender')}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tokens.brandLavender,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr(tagline),
                            style: TextStyle(
                              fontSize: 13.5,
                              color: tokens.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    // Purpose Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            LucideIcons.quote,
                            size: 20,
                            color: tokens.brandLavender,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tr('Lunera was created as a quiet, private sanctuary—so caring for your body, daily rhythms, voice, and peace of mind feels gentle, empowering, and completely yours.'),
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                fontWeight: FontWeight.w500,
                                color: tokens.textPrimary.withValues(alpha: 0.90),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Section: Brand Philosophy
                    Row(
                      children: [
                        Icon(
                          LucideIcons.heart,
                          size: 16,
                          color: tokens.brandLavender,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr('Brand Philosophy'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    _LoreCard(
                      icon: LucideIcons.activity,
                      iconColor: tokens.brandLavender,
                      title: tr('Gentle Personal Rhythms'),
                      description: tr(
                        'Every body moves at its own cadence. Lunera honors your daily rhythms, care routines, and quiet milestones without pressure or streak guilt.',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LoreCard(
                      icon: LucideIcons.shield,
                      iconColor: C.amber,
                      title: tr('Discreet & Private by Default'),
                      description: tr(
                        'Your personal life stays yours. Lunera guards your space with offline-first storage, AES-256-GCM encrypted backups, biometric lock, and a Decoy Calculator.',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LoreCard(
                      icon: LucideIcons.compass,
                      iconColor: Pastel.mint,
                      title: tr('Body, Voice & Calm Sanctuary'),
                      description: tr(
                        'One quiet home for Movement Coach, RAM-only Voice Pitch Studio, Gentle Breath, Warm Lantern, an adaptive Companion, and private reflections.',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _LoreCard(
                      icon: LucideIcons.paintbrush,
                      iconColor: Pastel.sky,
                      title: tr('Deep Twilight Lavender'),
                      description: tr(
                        'A Deep Twilight Lavender smoked-glass interface with luminous lavender and sky-blue accents—built for calm readability instead of sterile hospital charts.',
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Section: Core Principles
                    Row(
                      children: [
                        Icon(
                          LucideIcons.shieldCheck,
                          size: 16,
                          color: tokens.brandLavender,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr('Core Principles'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _PrincipleRow(
                      icon: LucideIcons.zap,
                      title: tr('Offline-First Architecture'),
                      subtitle: tr(
                        'Fast local storage with zero network dependency and complete data ownership.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PrincipleRow(
                      icon: LucideIcons.fingerprintPattern,
                      title: tr('Biometric & Privacy Guard'),
                      subtitle: tr(
                        'Instant privacy shield, decoy calculator mode, and discreet masked push alerts.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PrincipleRow(
                      icon: LucideIcons.sparkles,
                      title: tr('Gentle Guided Care'),
                      subtitle: tr(
                        'Calm step-by-step care routines, adaptive Movement Coach, and RAM-only voice practice.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PrincipleRow(
                      icon: LucideIcons.bellRing,
                      title: tr('Precision Reminders'),
                      subtitle: tr(
                        'Alarm-manager powered routine reminders, hydration nudges, and supply alerts.',
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Section: Medical Disclaimer
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: C.coral.withValues(alpha: 0.34),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            LucideIcons.stethoscope,
                            size: 20,
                            color: C.coral,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Medical Disclaimer'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: C.coral,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$appName ${tr('is a tracking and reminder tool, not a substitute for medical advice. ')}${tr('Estimated levels use an average model and can differ from lab results. Dosing decisions always stay with your doctor.')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.48,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Section: App Information & Transparency
                    Row(
                      children: [
                        Icon(
                          LucideIcons.info,
                          size: 16,
                          color: tokens.brandLavender,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tr('App Information'),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Column(
                        children: [
                          _MetaRow(
                            label: tr('Developer'),
                            value: 'Valynlove / Lunera Team',
                          ),
                          Divider(height: 16, color: tokens.border),
                          _MetaRow(
                            label: tr('License'),
                            value: 'MIT License (Open Source)',
                          ),
                          Divider(height: 16, color: tokens.border),
                          _MetaRow(
                            label: tr('Source Code'),
                            value: tr('GitHub Repository'),
                            isLink: true,
                            onTap: () {
                              UpdateCheckerService.openUrl(
                                'https://github.com/valynlove/lunera',
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Action buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: tokens.textPrimary,
                              side: BorderSide(color: tokens.border),
                              backgroundColor: tokens.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(LucideIcons.bookOpen, size: 17),
                            label: Text(
                              tr('Version Changelog'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(context).pop();
                              showAppChangelogSheet(context);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: C.moonlight,
                              foregroundColor: C.obsidianInk,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(
                              LucideIcons.messageSquare,
                              size: 17,
                            ),
                            label: Text(
                              tr('Send Feedback'),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () {
                              UpdateCheckerService.openUrl(
                                'https://github.com/valynlove/lunera/issues',
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LoreCard extends StatelessWidget {
  const _LoreCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: iconColor.withValues(alpha: 0.24)),
            ),
            child: Icon(icon, color: iconColor, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrincipleRow extends StatelessWidget {
  const _PrincipleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tokens.border),
          ),
          child: Icon(icon, color: tokens.brandLavender, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: tokens.textSecondary,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
    this.isLink = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool isLink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: tokens.textSecondary,
          ),
        ),
        if (isLink)
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.brandLavender,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    LucideIcons.externalLink,
                    size: 15,
                    color: tokens.brandLavender,
                  ),
                ],
              ),
            ),
          )
        else
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
      ],
    );
  }
}
