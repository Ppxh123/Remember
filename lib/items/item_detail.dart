import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app/remember_theme.dart';
import '../reminders/reminder_dialog.dart';
import '../reminders/reminders.dart';
import 'item_entries.dart';
import 'item_expiry.dart';
import 'item_expiry_dialog.dart';
import 'item_form.dart';
import 'item_photo.dart';
import 'item_photo_picker.dart';

class ItemDetails extends StatefulWidget {
  const ItemDetails({
    required this.item,
    required this.photos,
    required this.today,
    required this.onUpdate,
    required this.entries,
    required this.pickPhotos,
    required this.editor,
    required this.onChanged,
    this.reminders,
    super.key,
  });

  final ItemEntry item;
  final Future<List<Uint8List>> photos;
  final DateTime today;
  final Future<void> Function(ItemExpiry?) onUpdate;
  final ItemEntries entries;
  final PickItemPhotos pickPhotos;
  final ItemEditor? editor;
  final VoidCallback onChanged;
  final Reminders? reminders;

  @override
  State<ItemDetails> createState() => _ItemDetailsState();
}

class _ItemDetailsState extends State<ItemDetails> {
  late ItemExpiry? _expiry = widget.item.expiry;
  bool _saving = false;

  Future<void> _editExpiry() async {
    final reminders = widget.reminders;
    final selected = await showDialog<ExpiryEdit>(
      context: context,
      builder: (_) =>
          ItemExpiryDialog(today: widget.today, initialExpiry: _expiry),
    );
    if (selected == null || !mounted) return;
    setState(() => _saving = true);
    final onUpdate = widget.onUpdate;
    var written = false;
    Future<void> update() async {
      await onUpdate(selected.expiry);
      written = true;
      if (mounted) setState(() => _expiry = selected.expiry);
    }

    try {
      if (reminders == null) {
        await update();
      } else {
        await reminders.synchronize(update: update);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(written ? '到期日已保存，提醒重排失败，请重试' : '保存到期日失败，请重试'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editItem(List<Uint8List> photos) async {
    final editor = widget.editor!;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ItemForm(
          today: widget.today,
          entries: widget.entries,
          pickPhotos: widget.pickPhotos,
          initial: ItemEntry(
            id: widget.item.id,
            name: widget.item.name,
            purchasedOn: widget.item.purchasedOn,
            expiry: _expiry,
          ),
          initialPhotos: photos,
          update: (draft) =>
              _mutate(() => editor.updateItem(widget.item.id, draft)),
        ),
      ),
    );
    if (mounted && saved == true) Navigator.pop(context);
  }

  Future<void> _mutate(Future<void> Function() action) async {
    final reminders = widget.reminders;
    var written = false;
    Future<void> write() async {
      await action();
      written = true;
      widget.onChanged();
    }

    try {
      if (reminders == null) {
        await write();
      } else {
        await reminders.synchronize(update: write);
      }
    } catch (_) {
      if (!written) rethrow;
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('物品已更新，提醒重排失败')));
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这件物品？'),
        content: const Text('物品、照片和提醒将从本机移除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      await _mutate(() => widget.editor!.deleteItem(widget.item.id));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('删除失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  int _photoIndex = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final purchased = widget.item.purchasedOn;
    final expiry = _expiry;
    final shelfLife = expiry?.shelfLife;
    final count = expiry?.date.difference(widget.today).inDays;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('物品详情')),
        body: SafeArea(
          child: FutureBuilder(
            future: widget.photos,
            builder: (context, snapshot) {
              final photos = snapshot.data ?? [];
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: pagePadding,
                    children: [
                      PageHeading(
                        widget.item.name,
                        actions: [
                          if (widget.editor != null && snapshot.hasData)
                            PageAction(
                              '编辑物品',
                              Icons.edit_outlined,
                              _saving ? null : () => _editItem(photos),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (snapshot.hasError)
                        const Text('照片读取失败，请重新打开物品')
                      else if (!snapshot.hasData)
                        const Center(child: CircularProgressIndicator())
                      else if (photos.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: groupRadius,
                          child: AspectRatio(
                            aspectRatio: 1.35,
                            child: PageView.builder(
                              itemCount: photos.length,
                              onPageChanged: (index) =>
                                  setState(() => _photoIndex = index),
                              itemBuilder: (context, index) => ItemPhoto(
                                photos[index],
                                cover: false,
                                label: '物品照片 ${index + 1}',
                              ),
                            ),
                          ),
                        ),
                        if (photos.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${_photoIndex + 1} / ${photos.length}',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        const SizedBox(height: 14),
                      ],
                      if (count != null || purchased != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  count == null
                                      ? '已持有'
                                      : count < 0
                                      ? '已过期'
                                      : '到期倒计时',
                                  style: theme.textTheme.bodySmall,
                                ),
                                Text(
                                  count == 0
                                      ? '今日到期'
                                      : '${count?.abs() ?? widget.today.difference(purchased!).inDays.clamp(0, 3652058)} 天',
                                  style: theme.textTheme.headlineSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 14),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('物品信息', style: theme.textTheme.titleMedium),
                              if (purchased != null)
                                Text(itemPurchaseLabel(context, purchased)),
                              if (expiry != null)
                                Text(expiryLabel(context, expiry)),
                              if (shelfLife != null) ...[
                                Text(
                                  '生产日期 ${MaterialLocalizations.of(context).formatFullDate(shelfLife.producedOn)}',
                                ),
                                Text(
                                  '保质期 ${shelfLife.amount} ${shelfLife.unit.label}',
                                ),
                              ],
                              if (purchased == null && expiry == null)
                                const Text('尚未设置购入日期或到期日'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.schedule),
                              title: const Text('设置到期日'),
                              onTap: _saving ? null : _editExpiry,
                            ),
                            if (expiry != null && widget.reminders != null)
                              ListTile(
                                leading: const Icon(
                                  Icons.notifications_outlined,
                                ),
                                title: const Text('设置到期提醒'),
                                onTap: _saving
                                    ? null
                                    : () => editReminder(
                                        context,
                                        widget.reminders!,
                                        (
                                          scope: ReminderScope.item,
                                          id: widget.item.id,
                                        ),
                                      ),
                              ),
                            if (widget.editor != null)
                              ListTile(
                                leading: Icon(
                                  Icons.delete_outline,
                                  color: theme.colorScheme.error,
                                ),
                                title: const Text('删除物品'),
                                onTap: _saving ? null : _delete,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
