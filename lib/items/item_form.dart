import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/remember_ui.dart';
import '../dates/date_picker_sheet.dart';
import 'item_entries.dart';
import 'item_expiry.dart';
import 'item_expiry_dialog.dart';
import 'item_photo_picker.dart';

class ItemForm extends StatefulWidget {
  const ItemForm({
    required this.today,
    required this.entries,
    required this.pickPhotos,
    this.initial,
    this.update,
    super.key,
  });

  final DateTime today;
  final ItemEntries entries;
  final ItemDraft? initial;
  final Future<void> Function(ItemDraft)? update;
  final PickItemPhotos pickPhotos;

  @override
  State<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<ItemForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _photos = [...?widget.initial?.photos];
  late DateTime? _purchasedOn = widget.initial?.purchasedOn;
  late ItemExpiry? _expiry = widget.initial?.expiry;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_recoverPhotos());
  }

  Future<void> _recoverPhotos() async {
    try {
      final recovered = await recoverItemPhotos();
      if (mounted) setState(() => _photos.addAll(recovered));
    } catch (_) {
      if (mounted) setState(() => _error = '无法恢复上次选择的照片');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _choosePurchaseDate() async {
    FocusScope.of(context).unfocus();
    final date = await pickGregorianDate(
      context,
      initialDate: _purchasedOn ?? widget.today,
      today: widget.today,
      lastDate: widget.today,
    );
    if (mounted && date != null) {
      setState(() {
        _purchasedOn = date;
        _error = null;
      });
    }
  }

  Future<void> _pick(ItemPhotoSource source) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photos = await widget.pickPhotos(source);
      if (mounted) setState(() => _photos.addAll(photos));
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = switch (error) {
            PlatformException(code: 'camera_access_denied') => '请允许相机权限后重试',
            PlatformException(code: 'no_available_camera') => '相机不可用，可从相册选择照片',
            _ => '无法读取照片，请重试',
          };
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _validPurchase =>
      _purchasedOn != null && !_purchasedOn!.isAfter(widget.today);

  bool get _expiryConflict =>
      _purchasedOn != null &&
      (_expiry?.precedesPurchase(_purchasedOn!) ?? false);

  Future<void> _clearPurchaseDate() async {
    if (_expiry != null &&
        !await confirmRemoval(
          context,
          title: '清除购入日期？',
          message: '到期日和关联提醒也会一起清除。',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _purchasedOn = null;
      _expiry = null;
      _error = null;
    });
  }

  Future<void> _chooseExpiry() async {
    if (!_validPurchase) return;
    FocusScope.of(context).unfocus();
    final selected = await pickItemExpiry(
      context,
      today: widget.today,
      purchasedOn: _purchasedOn!,
      initial: _expiry,
    );
    if (mounted && selected != null) {
      setState(() {
        _expiry = selected.expiry;
        _error = null;
      });
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_purchasedOn?.isAfter(widget.today) ?? false) {
      setState(() => _error = '购入日期不能晚于今天，请修改或清除');
      return;
    }
    if (_expiry != null && !_validPurchase) {
      setState(() => _error = '请先填写购入日期，或清除原有到期日');
      return;
    }
    if (_expiryConflict) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final draft = ItemDraft(
        name: _name.text.trim(),
        purchasedOn: _purchasedOn,
        expiry: _expiry,
        photos: List.of(_photos),
      );
      final update = widget.update;
      if (update == null) {
        await widget.entries.addItem(draft);
      } else {
        await update(draft);
      }
      if (mounted) {
        HapticFeedback.lightImpact();
        Navigator.of(context).pop(draft);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '保存失败，请重试';
          _busy = false;
        });
      }
    }
  }

  Future<void> _choosePhotoSource() async {
    final source = await showChoices(
      context,
      title: '添加照片',
      options: const {
        ItemPhotoSource.camera: '拍照',
        ItemPhotoSource.gallery: '从相册选择',
      },
    );
    if (source != null && mounted) await _pick(source);
  }

  @override
  Widget build(BuildContext context) {
    final locale = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: 70,
          leading: RememberPress.button(
            TextButton(
              onPressed: _busy ? null : () => Navigator.maybePop(context),
              child: const Text('取消'),
            ),
          ),
          title: Text(widget.initial == null ? '新建物品' : '编辑物品'),
          actions: [
            RememberPress.button(
              TextButton(
                onPressed: _busy ? null : _save,
                child: const Text('保存物品'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: PageWidth(
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  CustomPaint(
                    foregroundPainter: _PhotoBorder(colors.outlineVariant),
                    child: Material(
                      color: colors.surfaceContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _busy ? null : _choosePhotoSource,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              const Icon(Icons.photo_camera_outlined, size: 30),
                              const SizedBox(height: 8),
                              Text('添加照片', style: theme.textTheme.titleMedium),
                              const SizedBox(height: 4),
                              Text(
                                '拍照或从相册选择 · 选填',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_photos.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 96,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _photos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) => Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(
                                _photos[index],
                                width: 96,
                                height: 96,
                                cacheWidth: 192,
                                fit: BoxFit.cover,
                                semanticLabel: '照片 ${index + 1}',
                                errorBuilder: (_, _, _) => const SizedBox(
                                  width: 96,
                                  height: 96,
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              width: 48,
                              height: 48,
                              child: IconButton.filledTonal(
                                tooltip: '移除照片 ${index + 1}',
                                style: IconButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => setState(
                                        () => _photos.removeAt(index),
                                      ),
                                icon: const Icon(Icons.close, size: 16),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),
                  SurfaceGroup(
                    children: [
                      RememberNameField(
                        controller: _name,
                        enabled: !_busy,
                        hint: '输入物品名称',
                        validator: (text) => text == null || text.trim().isEmpty
                            ? '请输入物品名称'
                            : null,
                      ),
                      const Divider(indent: 16, endIndent: 16),
                      ListTile(
                        title: const Text('购入日期'),
                        subtitle: Text(
                          _purchasedOn == null
                              ? '未设置'
                              : locale.formatFullDate(_purchasedOn!),
                        ),
                        onTap: _busy ? null : _choosePurchaseDate,
                        trailing: _purchasedOn == null
                            ? const Icon(Icons.chevron_right, size: 18)
                            : IconButton(
                                tooltip: '清除购入日期',
                                onPressed: _busy ? null : _clearPurchaseDate,
                                icon: const Icon(Icons.close),
                              ),
                      ),
                      const Divider(indent: 16, endIndent: 16),
                      ListTile(
                        title: const Text('设置到期日'),
                        subtitle: Text(
                          !_validPurchase
                              ? _expiry == null
                                    ? '请先填写购入日期'
                                    : '${expiryLabel(context, _expiry!)} · 请校正购入日期'
                              : _expiry == null
                              ? '未设置'
                              : _expiryConflict
                              ? '${expiryLabel(context, _expiry!)} · $expiryBeforePurchase'
                              : expiryLabel(context, _expiry!),
                          style: _expiryConflict
                              ? TextStyle(color: colors.error)
                              : null,
                        ),
                        trailing: !_validPurchase && _expiry != null
                            ? IconButton(
                                tooltip: '清除到期日',
                                onPressed: _busy
                                    ? null
                                    : () => setState(() {
                                        _expiry = null;
                                        _error = null;
                                      }),
                                icon: const Icon(Icons.close),
                              )
                            : const Icon(Icons.chevron_right, size: 18),
                        onTap: _busy || !_validPurchase ? null : _chooseExpiry,
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '仅名称必填，照片和日期均可选填。',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (_error case final message?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoBorder extends CustomPainter {
  const _PhotoBorder(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final metrics =
        (Path()..addRRect(
              RRect.fromRectAndRadius(
                (Offset.zero & size).deflate(.5),
                const Radius.circular(22),
              ),
            ))
            .computeMetrics();
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final path in metrics) {
      for (double start = 0; start < path.length; start += 8) {
        canvas.drawPath(
          path.extractPath(start, (start + 4).clamp(0, path.length)),
          stroke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PhotoBorder oldDelegate) => oldDelegate.color != color;
}
