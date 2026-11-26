import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../reminders/reminder_dialog.dart';
import '../reminders/reminders.dart';
import 'item_entries.dart';
import 'item_expiry.dart';
import 'item_expiry_dialog.dart';
import 'item_form.dart';
import 'item_photo_picker.dart';

class ItemsPage extends StatefulWidget {
  const ItemsPage({
    required this.entries,
    required this.today,
    required this.pickPhotos,
    this.reminders,
    super.key,
  });

  final ItemEntries entries;
  final DateTime today;
  final PickItemPhotos pickPhotos;
  final Reminders? reminders;

  @override
  State<ItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends State<ItemsPage> {
  late Future<List<ItemEntry>> _entries = widget.entries.readItems();

  void _reload() {
    final entries = widget.entries.readItems();
    setState(() {
      _entries = entries;
    });
  }

  Future<void> _add() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ItemForm(
          today: widget.today,
          entries: widget.entries,
          pickPhotos: widget.pickPhotos,
        ),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  void _open(ItemEntry item) {
    final photos = widget.entries.readItemPhotos(item.id);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _ItemDetails(
          item: item,
          photos: photos,
          today: widget.today,
          onUpdate: (expiry) async {
            await widget.entries.updateItemExpiry(item.id, expiry);
            if (mounted) _reload();
          },
          reminders: widget.reminders,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('物品记录', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 12),
              Expanded(
                child: FutureBuilder(
                  future: _entries,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: TextButton(
                          onPressed: _reload,
                          child: const Text('读取失败，重试'),
                        ),
                      );
                    }
                    final entries = snapshot.data;
                    if (entries == null) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (entries.isEmpty) {
                      return const Center(child: Text('还没有物品记录'));
                    }
                    return ListView.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = entries[index];
                        return Card(
                          margin: EdgeInsets.zero,
                          child: ListTile(
                            leading: const Icon(Icons.inventory_2_outlined),
                            title: Text(item.name),
                            subtitle:
                                item.purchasedOn == null && item.expiry == null
                                ? null
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (item.purchasedOn
                                          case final purchased?)
                                        Text(
                                          _purchaseLabel(context, purchased),
                                        ),
                                      if (item.expiry case final expiry?)
                                        Text(expiry.statusOn(widget.today)),
                                    ],
                                  ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _open(item),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: const Text('添加物品'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _purchaseLabel(BuildContext context, DateTime date) =>
    '购入日期 ${MaterialLocalizations.of(context).formatFullDate(date)}';

class _ItemDetails extends StatefulWidget {
  const _ItemDetails({
    required this.item,
    required this.photos,
    required this.today,
    required this.onUpdate,
    this.reminders,
  });

  final ItemEntry item;
  final Future<List<Uint8List>> photos;
  final DateTime today;
  final Future<void> Function(ItemExpiry?) onUpdate;
  final Reminders? reminders;

  @override
  State<_ItemDetails> createState() => _ItemDetailsState();
}

class _ItemDetailsState extends State<_ItemDetails> {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.item.name)),
      body: SafeArea(
        child: FutureBuilder(
          future: widget.photos,
          builder: (context, snapshot) {
            final values = snapshot.data ?? [];
            final showPhotoNotice = snapshot.hasError || !snapshot.hasData;
            final purchased = widget.item.purchasedOn;
            final expiry = _expiry;
            final shelfLife = expiry?.shelfLife;
            return ListView.builder(
              padding: const EdgeInsets.all(20),
              itemCount: 1 + values.length + (showPhotoNotice ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (purchased != null)
                          Text(_purchaseLabel(context, purchased)),
                        if (expiry != null) Text(expiryLabel(context, expiry)),
                        if (shelfLife != null) ...[
                          Text(
                            '生产日期 ${MaterialLocalizations.of(context).formatFullDate(shelfLife.producedOn)}',
                          ),
                          Text(
                            '保质期 ${shelfLife.amount} ${shelfLife.unit.label}',
                          ),
                        ],
                        OutlinedButton(
                          onPressed: _saving ? null : _editExpiry,
                          child: const Text('设置到期日'),
                        ),
                        if (expiry != null && widget.reminders != null)
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () =>
                                      editReminder(context, widget.reminders!, (
                                        scope: ReminderScope.item,
                                        id: widget.item.id,
                                      )),
                            icon: const Icon(Icons.notifications_outlined),
                            label: const Text('设置到期提醒'),
                          ),
                      ],
                    ),
                  );
                }
                if (showPhotoNotice && index == 1) {
                  return snapshot.hasError
                      ? const Text('照片读取失败，请重新打开物品')
                      : const Center(child: CircularProgressIndicator());
                }
                final photoIndex = index - 1;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      values[photoIndex],
                      semanticLabel: '物品照片 ${photoIndex + 1}',
                      errorBuilder: (_, _, _) => const Text('照片无法显示'),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
