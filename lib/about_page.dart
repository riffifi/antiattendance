import 'edition.dart';
import 'frontend/ambient_background.dart';
import 'about_logo.dart';

import 'frontend/flclashx/icons/app_glyphs.dart';
import 'frontend/flclashx/icons/glyph_icon.dart';

import 'package:antiattendance/frontend/typography.dart';

import 'campus_design.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'l10n.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key, this.version});

  final String? version;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  static final _repository = Uri.parse(
    'https://github.com/riffifi/antiattendance',
  );

  late final Future<String?> _version = _loadVersion();
  Future<String?> _loadVersion() async {
    if (widget.version != null) return widget.version;
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return null;
    }
  }

  Future<void> _copyRepository() async {
    try {
      await Clipboard.setData(ClipboardData(text: _repository.toString()));
      if (mounted) {
        CampusNotice.show(
          context,
          message: tr(
            context,
            'Ссылка на GitHub скопирована',
            'GitHub link copied',
          ),
        );
      }
    } catch (_) {
      if (mounted) CampusNotice.show(context, message: _repository.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = colors.onSurfaceVariant;
    return CampusScaffold(
      scrollBehind: true,
      appBar: CampusAppBar(
        centerTitle: true,
        title: Text(tr(context, 'О приложении', 'About')),
        actions: [
          IconButton.filledTonal(
            onPressed: _copyRepository,
            tooltip: 'GitHub',
            icon: const GlyphIcon(AppGlyphs.copy),
          ),
        ],
      ),
      body: AmbientBackground(
        child: CampusPageBody(
          maxWidth: 480,
          child: TopBarScroll(
            builder: (inset) => CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverPadding(
                  padding: inset + const EdgeInsets.fromLTRB(28, 20, 28, 0),
                  sliver: SliverFillRemaining(
                    hasScrollBody: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Spacer(),
                        const AboutLogo(size: 124),
                        const SizedBox(height: 12),
                        Semantics(
                          header: true,
                          child: Text(
                            isLite ? 'AA Lite' : 'AntiAttendance',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.8,
                                ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: const StadiumBorder(),
                            color: colors.primary.withValues(alpha: .12),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 5,
                            ),
                            child: FutureBuilder<String?>(
                              future: _version,
                              builder: (context, snapshot) => AaText(
                                snapshot.data == null
                                    ? '—'
                                    : 'v${snapshot.data}',
                                role: AaType.monoValue,
                                textAlign: TextAlign.center,
                                color: colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        AaText(
                          isLite
                              ? tr(
                                  context,
                                  'Отметка по QR-коду',
                                  'QR attendance',
                                )
                              : tr(
                                  context,
                                  'Пульс и расписание — в одном месте.',
                                  'Pulse and your schedule in one place.',
                                ),
                          textAlign: TextAlign.center,
                          color: muted,
                        ),
                        const SizedBox(height: 32),
                        const Spacer(flex: 2),
                        TextButton.icon(
                          onPressed: _copyRepository,
                          icon: const GlyphIcon(AppGlyphs.code, size: 20),
                          label: Text(
                            tr(context, 'Исходный код', 'Source code'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          tr(
                            context,
                            'Пароли не сохраняются. Приложение не является официальным сервисом МИРЭА.',
                            'Passwords are not saved. This is not an official MIREA app.',
                          ),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: muted, height: 1.55),
                        ),
                        const SizedBox(height: 36),
                      ],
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
