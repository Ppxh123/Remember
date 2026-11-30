import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../app/remember_theme.dart';
import 'date_entries.dart';

enum _ShareRatio {
  square('1:1', 1),
  portrait('4:5', 4 / 5),
  story('9:16', 9 / 16);

  const _ShareRatio(this.label, this.value);
  final String label;
  final double value;
}

class ShareCardPage extends StatefulWidget {
  const ShareCardPage({required this.entry, required this.today, super.key});

  static const channel = MethodChannel('io.github.ppxh123.remember/share_card');

  final DateEntry entry;
  final DateTime today;

  @override
  State<ShareCardPage> createState() => _ShareCardPageState();
}

class _ShareCardPageState extends State<ShareCardPage> {
  static const _presets = [
    (Color(0xFFECECF0), '银灰'),
    (Color(0xFF27272A), '石墨'),
    (Color(0xFFF1E7DB), '暖沙'),
    (Color(0xFFE0E8E4), '浅绿'),
  ];
  final _preview = GlobalKey();
  Color _background = _presets.first.$1;
  Uint8List? _photo;
  _ShareRatio _ratio = _ShareRatio.portrait;
  bool _brand = true;
  bool _busy = false;

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2160,
        maxHeight: 2160,
      );
      if (photo != null) {
        final bytes = await photo.readAsBytes();
        if (!mounted) return;
        final image = Image.memory(bytes);
        var failed = false;
        await precacheImage(
          image.image,
          context,
          onError: (_, _) => failed = true,
        );
        if (failed) throw StateError('Image decoding failed');
        if (mounted) setState(() => _photo = bytes);
      }
    } catch (_) {
      _message('无法读取相册图片，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _output(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary =
          _preview.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: 1080 / boundary.size.width,
      );
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('PNG encoding failed');
        if (!mounted) return;
        await ShareCardPage.channel.invokeMethod<void>(
          action,
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
        if (action == 'save') _message('图片已保存到系统相册');
      } finally {
        image.dispose();
      }
    } on PlatformException catch (error) {
      _message(
        error.code == 'photos_denied'
            ? '相册写入权限未开启，请在系统设置中允许莫忘添加照片'
            : '图片无法${action == 'save' ? '保存' : '分享'}，请重试',
      );
    } catch (_) {
      _message('图片生成失败，请重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickColor() async {
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => _ColorDialog(initial: _background),
    );
    if (mounted && color != null) {
      setState(() {
        _background = color;
        _photo = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('分享卡片')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: SingleChildScrollView(
              padding: pagePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 350),
                      child: RepaintBoundary(
                        key: _preview,
                        child: AspectRatio(
                          aspectRatio: _ratio.value,
                          child: _art(context),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('卡片背景', style: Theme.of(context).textTheme.titleMedium),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (color, label) in _presets)
                        ChoiceChip(
                          avatar: CircleAvatar(backgroundColor: color),
                          label: Text(label),
                          selected: _background == color && _photo == null,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() {
                                  _background = color;
                                  _photo = null;
                                }),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickColor,
                        icon: const Icon(Icons.palette_outlined),
                        label: const Text('自定义纯色'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickPhoto,
                        icon: const Icon(Icons.photo_outlined),
                        label: const Text('相册图片'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text('图片比例', style: Theme.of(context).textTheme.titleMedium),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final ratio in _ShareRatio.values)
                        ChoiceChip(
                          label: Text(ratio.label),
                          selected: _ratio == ratio,
                          onSelected: _busy
                              ? null
                              : (_) => setState(() => _ratio = ratio),
                        ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('显示莫忘标识'),
                    value: _brand,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _brand = value),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _output('share'),
                        icon: const Icon(Icons.ios_share),
                        label: const Text('分享'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _output('save'),
                        icon: const Icon(Icons.download),
                        label: const Text('保存图片'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _art(BuildContext context) {
    final entry = widget.entry;
    final occurrence = entry.occurrenceFor(widget.today);
    final days = occurrence.difference(widget.today).inDays;
    final dayLabel = MaterialLocalizations.of(
      context,
    ).formatFullDate(occurrence);
    final photo = _photo;
    final light = photo != null || _background.computeLuminance() < .19;
    const ink = Color(0xFF1D1D1F);
    const muted = Color(0xFF66666D);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: _background),
        if (photo != null) ...[
          Image.memory(photo, fit: BoxFit.cover),
          const ColoredBox(color: Color(0x42000000)),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final unit = constraints.maxWidth / 350;
            return Padding(
              padding: EdgeInsets.all(24 * unit),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_brand) ...[
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8 * unit,
                        vertical: 4 * unit,
                      ),
                      decoration: BoxDecoration(
                        color: photo == null ? null : const Color(0xB3000000),
                        borderRadius: BorderRadius.circular(8 * unit),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5 * unit),
                            child: Image.asset(
                              'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
                              width: 22 * unit,
                            ),
                          ),
                          SizedBox(width: 7 * unit),
                          Text(
                            '莫忘 · Remember',
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              color: light ? Colors.white : ink,
                              fontSize: 13 * unit,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 14 * unit),
                  ],
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      vertical: 14 * unit,
                      horizontal: 10 * unit,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20 * unit),
                    ),
                    child: Column(
                      children: [
                        Text(
                          entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: ink,
                            fontSize: 19 * unit,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (days != 0)
                          Text(
                            days < 0 ? '已过' : '还有',
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(color: muted, fontSize: 12 * unit),
                          ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text.rich(
                            TextSpan(
                              text: days == 0 ? '今天' : days.abs().toString(),
                              children: [
                                if (days != 0)
                                  TextSpan(
                                    text: ' 天',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 17 * unit,
                                    ),
                                  ),
                              ],
                            ),
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w500,
                              fontSize: 51 * unit,
                              height: 1.1,
                              fontFeatures: const [
                                ui.FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        Divider(
                          height: 16 * unit,
                          color: const Color(0xFFE5E5EA),
                        ),
                        Text(
                          dayLabel,
                          textAlign: TextAlign.center,
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(color: muted, fontSize: 13 * unit),
                        ),
                        if (entry.lunarDate case final lunar?)
                          Text(
                            lunar.label,
                            textAlign: TextAlign.center,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(color: muted, fontSize: 12 * unit),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.initial});

  final Color initial;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late final _controller = TextEditingController(
    text: widget.initial
        .toARGB32()
        .toRadixString(16)
        .substring(2)
        .toUpperCase(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = _controller.text.trim().replaceFirst('#', '');
    final color = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(code)
        ? Color(0xFF000000 | int.parse(code, radix: 16))
        : null;
    return AlertDialog(
      title: const Text('自定义纯色'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          labelText: '十六进制颜色',
          prefixText: '#',
          hintText: 'F5F5F7',
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: color == null ? null : () => Navigator.pop(context, color),
          child: const Text('应用'),
        ),
      ],
    );
  }
}
