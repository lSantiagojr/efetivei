import 'package:material_ui/material_ui.dart';

import '../layout/breakpoints.dart';
import '../layout/desktop_page.dart';
import '../widgets/app_panel.dart';
import 'motion.dart';
import 'adaptive_layout.dart';
import 'app_theme.dart';
import 'appearance.dart';

/// Appearance editor. Pops with the chosen [Appearance] on save and with no
/// result on cancel; persistence is up to the caller.
class AppearanceScreen extends StatefulWidget {
  const AppearanceScreen({required this.initial, super.key});

  final Appearance initial;

  @override
  State<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<AppearanceScreen> {
  late Appearance appearance = widget.initial;

  void update(Appearance next) => setState(() => appearance = next);

  @override
  Widget build(BuildContext context) {
    final dark = appearance.dark;
    if (isDesktop(context)) {
      return AnimatedTheme(
        duration: Motion.of(context, Motion.theme),
        data: AppTheme.desktop(
          appearance.buildTheme(dark),
          reduceMotion: MediaQuery.disableAnimationsOf(context),
        ),
        child: Builder(builder: _desktop),
      );
    }
    return Theme(
      data: appearance.buildTheme(dark),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Aparência'),
            leading: IconButton(
              tooltip: 'Cancelar',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(RitmoTokens.pageInset),
            children: [
              const _Preview(),
              _Section(
                title: 'Modo',
                children: [
                  _Option(
                    label: 'Claro',
                    selected: !dark,
                    onSelected: () => update(appearance.copyWith(dark: false)),
                  ),
                  _Option(
                    label: 'Escuro',
                    selected: dark,
                    onSelected: () => update(appearance.copyWith(dark: true)),
                  ),
                ],
              ),
              _Section(
                title: 'Tema',
                children: [
                  for (final tone in AppearanceTone.values)
                    _Option(
                      label: tone.label,
                      swatch: tone.accent(dark),
                      selected:
                          appearance.tone == tone &&
                          appearance.button == tone &&
                          appearance.text == tone,
                      onSelected: () => update(appearance.withPreset(tone)),
                    ),
                ],
              ),
              _Section(
                title: 'Cor do botão',
                children: [
                  for (final tone in AppearanceTone.values)
                    _Option(
                      label: tone.label,
                      swatch: tone.accent(dark),
                      selected: appearance.button == tone,
                      onSelected: () =>
                          update(appearance.copyWith(button: tone)),
                    ),
                ],
              ),
              _Section(
                title: 'Cor do texto',
                children: [
                  for (final tone in AppearanceTone.values)
                    _Option(
                      label: tone.label,
                      swatch: tone.text(dark),
                      selected: appearance.text == tone,
                      onSelected: () => update(appearance.copyWith(text: tone)),
                    ),
                ],
              ),
              _Section(
                title: 'Fonte',
                children: [
                  for (final font in AppearanceFont.values)
                    _Option(
                      label: font.label,
                      fontFamily: font.family,
                      selected: appearance.font == font,
                      onSelected: () => update(appearance.copyWith(font: font)),
                    ),
                ],
              ),
              const SizedBox(height: RitmoTokens.sectionGap),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      RitmoTokens.minimumTapSize,
                      RitmoTokens.minimumTapSize,
                    ),
                  ),
                  onPressed: appearance == const Appearance()
                      ? null
                      : () => update(const Appearance()),
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Restaurar padrão'),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(
              RitmoTokens.pageInset,
              RitmoTokens.columnGap,
              RitmoTokens.pageInset,
              RitmoTokens.columnGap,
            ),
            child: actionPair(
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, RitmoTokens.actionHeight),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, appearance),
                child: const Text('Salvar'),
              ),
              RitmoTokens.columnGap,
            ),
          ),
        ),
      ),
    );
  }

  Widget _desktop(BuildContext context) {
    final dark = appearance.dark;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: DesktopPage(
        title: 'Aparência',
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 112,
              child: ListView(
                children: [
                  _Section(
                    title: 'Modo',
                    children: [
                      for (final value in [false, true])
                        ChoiceChip(
                          avatar: Icon(
                            value
                                ? Icons.dark_mode_outlined
                                : Icons.light_mode_outlined,
                          ),
                          label: Text(value ? 'Escuro' : 'Claro'),
                          selected: dark == value,
                          onSelected: (_) =>
                              update(appearance.copyWith(dark: value)),
                        ),
                    ],
                  ),
                  _Section(
                    title: 'Tema',
                    children: [
                      for (final tone in AppearanceTone.values)
                        _ThemeCard(
                          tone: tone,
                          dark: dark,
                          selected:
                              appearance.tone == tone &&
                              appearance.button == tone &&
                              appearance.text == tone,
                          onTap: () => update(appearance.withPreset(tone)),
                        ),
                    ],
                  ),
                  _Section(
                    title: 'Cor do botão',
                    children: [
                      for (final tone in AppearanceTone.values)
                        _Option(
                          label: tone.label,
                          swatch: tone.accent(dark),
                          selected: appearance.button == tone,
                          onSelected: () =>
                              update(appearance.copyWith(button: tone)),
                        ),
                    ],
                  ),
                  _Section(
                    title: 'Cor do texto',
                    children: [
                      for (final tone in AppearanceTone.values)
                        _Option(
                          label: tone.label,
                          swatch: tone.text(dark),
                          selected: appearance.text == tone,
                          onSelected: () =>
                              update(appearance.copyWith(text: tone)),
                        ),
                    ],
                  ),
                  _Section(
                    title: 'Fonte',
                    children: [
                      for (final font in AppearanceFont.values)
                        ChoiceChip(
                          avatar: Text(
                            'Aa',
                            style: TextStyle(fontFamily: font.family),
                          ),
                          label: Text(
                            font.label,
                            style: TextStyle(fontFamily: font.family),
                          ),
                          selected: appearance.font == font,
                          onSelected: (_) =>
                              update(appearance.copyWith(font: font)),
                        ),
                    ],
                  ),
                  const SizedBox(height: RitmoTokens.sectionGap),
                  Wrap(
                    spacing: RitmoTokens.columnGap,
                    runSpacing: RitmoTokens.columnGap,
                    children: [
                      FilledButton(
                        onPressed: () => Navigator.pop(context, appearance),
                        child: const Text('Salvar'),
                      ),
                      TextButton.icon(
                        onPressed: appearance == const Appearance()
                            ? null
                            : () => update(const Appearance()),
                        icon: const Icon(Icons.restart_alt),
                        label: const Text('Restaurar padrão'),
                      ),
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancelar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: RitmoTokens.columnGap),
            Expanded(
              flex: 100,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppPanel(
                      margin: EdgeInsets.zero,
                      color: colors.primaryContainer,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Prévia',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const Text('Seu próximo bloco'),
                        ],
                      ),
                    ),
                    const SizedBox(height: RitmoTokens.sectionGap),
                    const _Preview(),
                    const SizedBox(height: RitmoTokens.columnGap),
                    AppPanel(
                      margin: EdgeInsets.zero,
                      color: colors.secondaryContainer,
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            color: colors.onSecondaryContainer,
                          ),
                          const SizedBox(width: RitmoTokens.columnGap),
                          const Expanded(
                            child: Text('Prévia · Alternativa marcada'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      label: 'Prévia',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(RitmoTokens.sectionGap),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(RitmoTokens.optionRadius),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Direito Constitucional', style: theme.textTheme.titleMedium),
            const SizedBox(height: RitmoTokens.spacingUnit),
            Text(
              '12 de 20 questões resolvidas hoje',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: RitmoTokens.columnGap),
            const LinearProgressIndicator(value: 0.6),
            const SizedBox(height: RitmoTokens.sectionGap),
            FilledButton(
              onPressed: () {},
              child: const Text('Continuar estudo'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: RitmoTokens.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          const SizedBox(height: RitmoTokens.spacingUnit * 2),
          Wrap(
            spacing: RitmoTokens.spacingUnit * 2,
            runSpacing: RitmoTokens.spacingUnit,
            children: children,
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.swatch,
    this.fontFamily,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final Color? swatch;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dot = swatch;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontFamily: fontFamily)),
      selected: selected,
      onSelected: (_) => onSelected(),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      avatar: dot == null
          ? null
          : Container(
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
                border: Border.all(color: colors.outline),
              ),
            ),
      showCheckmark: dot == null,
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.tone,
    required this.dark,
    required this.selected,
    required this.onTap,
  });
  final AppearanceTone tone;
  final bool dark, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sample = Appearance(dark: dark)
        .withPreset(tone)
        .buildTheme(dark)
        .colorScheme;
    final accent = tone.accent(dark);
    return Semantics(
      selected: selected,
      button: true,
      child: SizedBox(
        width: 124,
        child: AppPanel(
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.all(RitmoTokens.columnGap),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedContainer(
                duration: Motion.of(context, Motion.theme),
                padding: const EdgeInsets.all(RitmoTokens.columnGap),
                decoration: BoxDecoration(
                  color: sample.surface,
                  borderRadius: BorderRadius.circular(RitmoTokens.optionRadius),
                  border: Border.all(
                    color: selected ? accent : sample.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final width in [52.0, 32.0]) ...[
                      Container(
                        width: width,
                        height: 4,
                        color: sample.onSurface,
                      ),
                      const SizedBox(height: RitmoTokens.spacingUnit),
                    ],
                    Container(
                      width: 48,
                      height: 12,
                      decoration: BoxDecoration(
                        color: sample.primary,
                        borderRadius: BorderRadius.circular(
                          RitmoTokens.actionRadius,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: RitmoTokens.spacingUnit),
              Row(
                children: [
                  Expanded(child: Text(tone.label)),
                  AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: Motion.of(context),
                    curve: Motion.spring,
                    child: Icon(Icons.check, color: accent),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
