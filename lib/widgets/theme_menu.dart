import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

/// App bar button that opens the theme sheet.
class ThemeMenuButton extends StatelessWidget {
  const ThemeMenuButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Theme',
    icon: const Icon(Icons.palette_outlined),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _ThemeSheet(),
    ),
  );
}

class _ThemeSheet extends StatefulWidget {
  const _ThemeSheet();

  @override
  State<_ThemeSheet> createState() => _ThemeSheetState();
}

class _ThemeSheetState extends State<_ThemeSheet> {
  static const _modes = [
    (ThemeMode.system, 'System', Icons.brightness_auto_outlined),
    (ThemeMode.light, 'Light', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
  ];

  /// True while the custom colour sliders are open.
  late bool editingCustom = themeController.value.isCustomAccent;

  TextStyle _label(BuildContext context) => TextStyle(
    color: context.muted,
    fontWeight: FontWeight.w700,
    fontSize: 13,
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ValueListenableBuilder<ThemeSettings>(
      valueListenable: themeController,
      builder: (context, settings, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Theme',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() => editingCustom = false);
                    themeController.reset();
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Appearance', style: _label(context)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: context.soft,
                  selectedForegroundColor: context.brandColor,
                  foregroundColor: context.muted,
                  side: BorderSide(color: context.border),
                ),
                segments: [
                  for (final mode in _modes)
                    ButtonSegment(
                      value: mode.$1,
                      label: Text(mode.$2),
                      icon: Icon(mode.$3, size: 18),
                    ),
                ],
                selected: {settings.mode},
                onSelectionChanged: (value) =>
                    themeController.setMode(value.first),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: settings.pureBlack,
              onChanged: themeController.setPureBlack,
              title: const Text(
                'Pure black dark mode',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            Text('Accent colour', style: _label(context)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final option in accentOptions)
                  _Swatch(
                    name: option.name,
                    color: option.color,
                    selected:
                        !editingCustom &&
                        option.color.toARGB32() == settings.accent.toARGB32(),
                    onTap: () {
                      setState(() => editingCustom = false);
                      themeController.setAccent(option.color);
                    },
                  ),
                _Swatch(
                  name: 'Custom',
                  color: settings.isCustomAccent ? settings.accent : null,
                  selected: editingCustom || settings.isCustomAccent,
                  onTap: () => setState(() => editingCustom = true),
                ),
              ],
            ),
            if (editingCustom || settings.isCustomAccent) ...[
              const SizedBox(height: 18),
              _CustomColor(accent: settings.accent),
            ],
          ],
        ),
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String name;

  /// Null draws the rainbow "custom" swatch.
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: name,
    child: Tooltip(
      message: name,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: color,
            gradient: color == null
                ? const SweepGradient(
                    colors: [
                      Color(0xFFE53935),
                      Color(0xFFFFB300),
                      Color(0xFF43A047),
                      Color(0xFF1E88E5),
                      Color(0xFF8E24AA),
                      Color(0xFFE53935),
                    ],
                  )
                : null,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? context.muted : Colors.transparent,
              width: 3,
            ),
          ),
          child: selected
              ? const Icon(Icons.check_rounded, color: Colors.white)
              : (color == null
                    ? const Icon(Icons.colorize_rounded, color: Colors.white)
                    : null),
        ),
      ),
    ),
  );
}

/// Hue, saturation and brightness sliders for a colour of the person's own.
/// Brightness stays in a range where white text is still readable.
class _CustomColor extends StatelessWidget {
  const _CustomColor({required this.accent});
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(accent);
    void change({double? hue, double? sat, double? val}) {
      themeController.setAccent(
        HSVColor.fromAHSV(
          1,
          hue ?? hsv.hue,
          (sat ?? hsv.saturation).clamp(0.3, 1.0).toDouble(),
          (val ?? hsv.value).clamp(0.35, 0.85).toDouble(),
        ).toColor(),
      );
    }

    Widget slider(String label, double value, double min, double max,
        ValueChanged<double> onChanged) =>
        Row(
          children: [
            SizedBox(
              width: 82,
              child: Text(label, style: const TextStyle(fontSize: 13.5)),
            ),
            Expanded(
              child: Slider(
                value: value.clamp(min, max).toDouble(),
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ],
        );

    return Column(
      children: [
        slider('Hue', hsv.hue, 0, 359, (v) => change(hue: v)),
        slider('Saturation', hsv.saturation, 0.3, 1, (v) => change(sat: v)),
        slider('Brightness', hsv.value, 0.35, 0.85, (v) => change(val: v)),
      ],
    );
  }
}
