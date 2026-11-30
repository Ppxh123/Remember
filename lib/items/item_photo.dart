import 'dart:typed_data';

import 'package:flutter/material.dart';

class ItemPhoto extends StatelessWidget {
  const ItemPhoto(this.bytes, {required this.cover, this.label, super.key});

  final Uint8List? bytes;
  final bool cover;
  final String? label;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: bytes == null
        ? const Center(child: Icon(Icons.inventory_2_outlined))
        : Image.memory(
            bytes!,
            fit: cover ? BoxFit.cover : BoxFit.contain,
            cacheWidth: cover ? 560 : null,
            semanticLabel: label,
            errorBuilder: (_, _, _) => const Center(child: Text('照片无法显示')),
          ),
  );
}

String itemPurchaseLabel(BuildContext context, DateTime date) =>
    '购入日期 ${MaterialLocalizations.of(context).formatFullDate(date)}';
