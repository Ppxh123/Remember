import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app/remember_ui.dart';
import 'date_entries.dart';

enum DateImageRatio {
  square('1:1', 360),
  portrait('4:5', 450),
  story('9:16', 640);

  const DateImageRatio(this.label, this.height);
  final String label;
  final double height;
}

class DateSharePage extends StatefulWidget {
  const DateSharePage({super.key, required this.entry, required this.today});

  final DateEntry entry;
  final DateTime today;
  static const channel = MethodChannel(
    'io.github.ppxh123.remember/date_images',
  );

  @override
  State<DateSharePage> createState() => _DateSharePageState();
}

class _DateSharePageState extends State<DateSharePage> {
  static const _backgrounds = [
    Color(0xFFE6E6E8),
    Colors.white,
    Color(0xFF27272A),
    Color(0xFFC7C7CC),
  ];
  final _preview = GlobalKey();
  Color _background = _backgrounds.first;
  Uint8List? _photo;
  bool _customBackground = false;
  DateImageRatio _ratio = DateImageRatio.square;
  bool _showBrand = true;
  bool _busy = false;
  bool _exporting = false;

  void _reset() => setState(() {
    _background = _backgrounds.first;
    _photo = null;
    _customBackground = false;
    _ratio = DateImageRatio.square;
    _showBrand = true;
  });

  void _chooseBackground(Color color, {bool custom = false}) => setState(() {
    _background = color;
    _photo = null;
    _customBackground = custom;
  });

  Future<void> _pickColor() async {
    final color = await showRememberSheet<Color>(
      context,
      wrapContent: false,
      builder: (_) => _ColorPicker(initial: _background),
    );
    if (mounted && color != null) _chooseBackground(color, custom: true);
  }

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 90,
        requestFullMetadata: false,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      var failed = false;
      await precacheImage(
        MemoryImage(bytes),
        context,
        onError: (_, _) => failed = true,
      );
      if (!mounted) return;
      if (failed) {
        _message('照片无法显示，请选择另一张照片');
      } else {
        setState(() {
          _photo = bytes;
          _customBackground = false;
        });
      }
    } catch (_) {
      if (mounted) _message('读取背景照片失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) => showRememberToast(context, value);

  Future<void> _export({required bool share}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _exporting = true;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary =
          _preview.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('Preview not rendered');
      final image = await boundary.toImage(pixelRatio: 3);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('PNG conversion failed');
        if (!mounted) return;
        await DateSharePage.channel.invokeMethod<void>(
          share ? 'share' : 'save',
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
      if (mounted && !share) _message('图片已保存到相册');
    } on PlatformException catch (error) {
      if (mounted && error.code != 'cancelled') {
        _message(
          error.code == 'permission_denied' ? '没有相册写入权限，图片未保存' : '图片操作失败，请重试',
        );
      }
    } catch (_) {
      if (mounted) _message('无法生成图片，请重试');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _exporting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final animation = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 270);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('分享卡片'),
          actions: [
            RememberPress.button(
              TextButton(
                onPressed: _busy ? null : _reset,
                child: const Text('重置'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: PageWidth(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RememberAnimatedSize(
                    duration: animation,
                    curve: const Cubic(.2, .78, .25, 1),
                    alignment: Alignment.topCenter,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: AspectRatio(
                        aspectRatio: 360 / _ratio.height,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: RepaintBoundary(
                            key: _preview,
                            child: _DateImage(
                              key: ValueKey(_exporting),
                              entry: widget.entry,
                              today: widget.today,
                              height: _ratio.height,
                              color: _background,
                              photo: _photo,
                              showBrand: _showBrand,
                              animate:
                                  !_exporting && animation != Duration.zero,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('卡片背景', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (index, color) in _backgrounds.indexed)
                        Semantics(
                          selected:
                              _photo == null &&
                              !_customBackground &&
                              _background == color,
                          child: IconButton(
                            tooltip: const ['雾灰', '白色', '炭黑', '银灰'][index],
                            style: IconButton.styleFrom(
                              backgroundColor: color,
                              foregroundColor: color.computeLuminance() > .45
                                  ? Colors.black
                                  : Colors.white,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(color: colors.outlineVariant),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              minimumSize: const Size.square(48),
                            ),
                            onPressed: _busy
                                ? null
                                : () => _chooseBackground(color),
                            icon: Icon(
                              _photo == null &&
                                      !_customBackground &&
                                      _background == color
                                  ? Icons.check
                                  : null,
                            ),
                          ),
                        ),
                      Semantics(
                        selected: _customBackground,
                        child: CircleAction(
                          label: '自定义颜色',
                          icon: Icons.palette_outlined,
                          primary: _customBackground,
                          onPressed: _busy ? null : _pickColor,
                        ),
                      ),
                      Semantics(
                        selected: _photo != null,
                        child: CircleAction(
                          label: '选择背景图片',
                          icon: Icons.photo_outlined,
                          primary: _photo != null,
                          onPressed: _busy ? null : _pickPhoto,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SurfaceGroup(
                    children: [
                      RememberSwitchTile(
                        title: const Text('显示莫忘标识'),
                        value: _showBrand,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _showBrand = value),
                      ),
                      const Divider(indent: 16, endIndent: 16),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            const Expanded(child: Text('图片比例')),
                            Expanded(
                              flex: 3,
                              child: RememberSegments<DateImageRatio>(
                                values: {
                                  for (final value in DateImageRatio.values)
                                    value: value.label,
                                },
                                selected: _ratio,
                                onSelect: _busy
                                    ? null
                                    : (value) => setState(() => _ratio = value),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(20, 8, 20, 10),
          child: PageWidth(
            child: Row(
              children: [
                Expanded(
                  child: RememberPress.button(
                    OutlinedButton(
                      onPressed: _busy ? null : () => _export(share: true),
                      child: const Text('分享'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RememberPress.button(
                    FilledButton(
                      onPressed: _busy ? null : () => _export(share: false),
                      child: Text(_busy ? '处理中…' : '保存图片'),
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

class _DateImage extends StatelessWidget {
  const _DateImage({
    super.key,
    required this.entry,
    required this.today,
    required this.height,
    required this.color,
    required this.photo,
    required this.showBrand,
    required this.animate,
  });

  final DateEntry entry;
  final DateTime today;
  final double height;
  final Color color;
  final Uint8List? photo;
  final bool showBrand;
  final bool animate;

  Widget _brand(Widget child) => TweenAnimationBuilder<double>(
    tween: Tween(end: showBrand ? 1 : 0),
    duration: animate ? const Duration(milliseconds: 180) : Duration.zero,
    curve: const Cubic(.2, .78, .25, 1),
    builder: (context, opacity, child) => opacity == 0
        ? const SizedBox.shrink()
        : ClipRect(
            child: Align(
              heightFactor: opacity,
              child: Opacity(opacity: opacity, child: child),
            ),
          ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final date = entry.occurrenceFor(today);
    final days = date.difference(today).inDays;
    final dates = MaterialLocalizations.of(context);
    final base = Theme.of(context).textTheme;
    const ink = Color(0xFF1D1D1F);
    final brandColor = photo != null || color.computeLuminance() < .35
        ? Colors.white
        : ink;
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: 360,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: animate
                  ? const Duration(milliseconds: 200)
                  : Duration.zero,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: DecoratedBox(
                key: ValueKey((color, photo)),
                decoration: BoxDecoration(
                  color: color,
                  image: photo == null
                      ? null
                      : DecorationImage(
                          image: MemoryImage(photo!),
                          fit: BoxFit.cover,
                          colorFilter: const ColorFilter.mode(
                            Colors.black26,
                            BlendMode.darken,
                          ),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _brand(
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        '莫 忘 · REMEMBER',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: brandColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            const Spacer(),
                            Flexible(
                              flex: 3,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: SizedBox(
                                  width: 275,
                                  child: Text(
                                    entry.title,
                                    textAlign: TextAlign.center,
                                    style: base.titleLarge?.copyWith(
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (days != 0)
                              Text(
                                days > 0 ? '还有' : '已过',
                                style: const TextStyle(
                                  color: Color(0xFF66666D),
                                  fontSize: 14,
                                ),
                              ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: days == 0 ? '今天' : '${days.abs()}',
                                      style: TextStyle(
                                        fontSize: days == 0 ? 56 : 72,
                                        fontWeight: FontWeight.w500,
                                        height: 1.15,
                                        fontFeatures: const [
                                          ui.FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    if (days != 0)
                                      const TextSpan(
                                        text: '  天',
                                        style: TextStyle(
                                          fontSize: 17,
                                          color: Color(0xFF66666D),
                                        ),
                                      ),
                                  ],
                                ),
                                style: const TextStyle(color: ink),
                                textAlign: TextAlign.center,
                                softWrap: false,
                              ),
                            ),
                            const Divider(height: 20, color: Color(0xFFE5E5EA)),
                            Text(
                              dates.formatFullDate(date),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: ink, fontSize: 14),
                            ),
                            if (entry.lunarDate case final lunar?)
                              Text(
                                lunar.label,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF66666D),
                                  fontSize: 12,
                                ),
                              ),
                            const Spacer(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _brand(
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        '记住每一个值得记住的日子',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: brandColor, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({required this.initial});
  final Color initial;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late final channels = [widget.initial.r, widget.initial.g, widget.initial.b];

  @override
  Widget build(BuildContext context) {
    final color = Color.from(
      alpha: 1,
      red: channels[0],
      green: channels[1],
      blue: channels[2],
    );
    return PageWidth(
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Text(
                  '自定义背景颜色',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 12),
              ColoredBox(color: color, child: const SizedBox(height: 36)),
              for (final (index, label) in ['红', '绿', '蓝'].indexed)
                Row(
                  children: [
                    SizedBox(width: 20, child: Text(label)),
                    Expanded(
                      child: Slider(
                        value: channels[index],
                        onChanged: (value) =>
                            setState(() => channels[index] = value),
                        semanticFormatterCallback: (value) =>
                            '$label ${(value * 255).round()}',
                      ),
                    ),
                  ],
                ),
              RememberPress.button(
                FilledButton(
                  onPressed: () => Navigator.pop(context, color),
                  child: const Text('完成'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
