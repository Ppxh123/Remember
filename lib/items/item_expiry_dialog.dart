import 'package:flutter/material.dart';

import '../app/remember_ui.dart';
import '../dates/date_picker_sheet.dart';
import 'item_expiry.dart';

typedef ExpiryEdit = ({ItemExpiry? expiry});

Future<ExpiryEdit?> pickItemExpiry(
  BuildContext context, {
  required DateTime today,
  required DateTime purchasedOn,
  ItemExpiry? initial,
}) => showRememberSheet(
  context,
  builder: (_) => ItemExpiryDialog(
    today: today,
    purchasedOn: purchasedOn,
    initialExpiry: initial,
  ),
);

class ItemExpiryDialog extends StatefulWidget {
  const ItemExpiryDialog({
    required this.today,
    required this.purchasedOn,
    this.initialExpiry,
    super.key,
  });

  final DateTime today;
  final DateTime purchasedOn;
  final ItemExpiry? initialExpiry;

  @override
  State<ItemExpiryDialog> createState() => _ItemExpiryDialogState();
}

class _ItemExpiryDialogState extends State<ItemExpiryDialog> {
  late final _quantity = TextEditingController(
    text: '${widget.initialExpiry?.shelfLife?.amount ?? 1}',
  );
  late DateTime _directDate = widget.initialExpiry?.date ?? widget.today;
  late DateTime _producedOn =
      widget.initialExpiry?.shelfLife?.producedOn ?? widget.today;
  late ShelfLifeUnit _unit =
      widget.initialExpiry?.shelfLife?.unit ?? ShelfLifeUnit.days;
  late bool _calculate = widget.initialExpiry?.shelfLife != null;
  String? _error;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final selected = await pickGregorianDate(
      context,
      initialDate: _calculate ? _producedOn : _directDate,
      today: widget.today,
      firstDate: _calculate ? null : widget.purchasedOn,
    );
    if (selected == null || !mounted) return;
    final date = DateTime.utc(selected.year, selected.month, selected.day);
    setState(() {
      _error = null;
      if (_calculate) {
        _producedOn = date;
      } else {
        _directDate = date;
      }
    });
  }

  ItemExpiry? get _preview {
    if (!_calculate) return ItemExpiry.direct(_directDate);
    final amount = int.tryParse(_quantity.text.trim());
    if (amount == null || amount < 1) return null;
    try {
      return ItemExpiry.calculated(
        ShelfLife(producedOn: _producedOn, amount: amount, unit: _unit),
      );
    } on ArgumentError {
      return null;
    }
  }

  void _confirm() {
    final expiry = _preview;
    if (expiry == null) {
      final amount = int.tryParse(_quantity.text.trim());
      setState(
        () =>
            _error = amount == null || amount < 1 ? '请输入正整数保质期' : '推算日期超出可录入范围',
      );
      return;
    }
    if (expiry.precedesPurchase(widget.purchasedOn)) {
      setState(() => _error = expiryBeforePurchase);
      return;
    }
    Navigator.pop(context, (expiry: expiry));
  }

  @override
  Widget build(BuildContext context) {
    final labels = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final preview = _preview;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(title: '设置到期日'),
        const SizedBox(height: 12),
        RememberSegments<bool>(
          values: const {false: '直接设置', true: '保质期推算'},
          selected: _calculate,
          onSelect: (value) => setState(() {
            _calculate = value;
            _error = null;
          }),
        ),
        const SizedBox(height: 12),
        SurfaceGroup(
          children: [
            ListTile(
              title: Text(_calculate ? '生产日期' : '到期日'),
              subtitle: Text(
                labels.formatFullDate(_calculate ? _producedOn : _directDate),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickDate,
            ),
            RememberAnimatedSize(
              alignment: Alignment.topCenter,
              child: !_calculate
                  ? const SizedBox.shrink()
                  : Column(
                      children: [
                        const Divider(indent: 16, endIndent: 16),
                        TextFormField(
                          controller: _quantity,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(labelText: '保质期'),
                          onChanged: (_) => setState(() => _error = null),
                        ),
                        const Divider(indent: 16, endIndent: 16),
                        DropdownButtonFormField<ShelfLifeUnit>(
                          initialValue: _unit,
                          decoration: const InputDecoration(labelText: '单位'),
                          items: [
                            for (final unit in ShelfLifeUnit.values)
                              DropdownMenuItem(
                                value: unit,
                                child: Text(unit.label),
                              ),
                          ],
                          onChanged: (unit) {
                            if (unit != null) {
                              setState(() {
                                _unit = unit;
                                _error = null;
                              });
                            }
                          },
                        ),
                      ],
                    ),
            ),
          ],
        ),
        if (_calculate && preview != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Text(
              '预计${expiryLabel(context, preview)}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_error case final message?)
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _confirm, child: const Text('确认到期日')),
        if (widget.initialExpiry != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (expiry: null as ItemExpiry?)),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            child: const Text('清除到期日'),
          ),
      ],
    );
  }
}

String expiryLabel(BuildContext context, ItemExpiry expiry) =>
    '到期日 ${MaterialLocalizations.of(context).formatFullDate(expiry.date)}';
