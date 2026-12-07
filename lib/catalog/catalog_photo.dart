import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'catalog_api.dart';

class CatalogPhoto extends StatefulWidget {
  const CatalogPhoto({
    super.key,
    required this.api,
    required this.uri,
    required this.large,
  });

  final CatalogApi api;
  final Uri? uri;
  final bool large;

  @override
  State<CatalogPhoto> createState() => _CatalogPhotoState();
}

class _CatalogPhotoState extends State<CatalogPhoto> {
  Future<Uint8List>? _bytes;

  void _load() {
    final uri = widget.uri;
    _bytes = uri == null ? null : widget.api.photo(uri);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CatalogPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri || oldWidget.api != widget.api) _load();
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.image_outlined)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: widget.large ? double.infinity : 72,
        height: widget.large ? 220 : 80,
        child: FutureBuilder<Uint8List>(
          future: _bytes,
          builder: (context, snapshot) {
            final bytes = snapshot.data;
            if (snapshot.connectionState != ConnectionState.done ||
                bytes == null) {
              return placeholder;
            }
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: widget.large ? 960 : 200,
              excludeFromSemantics: true,
              errorBuilder: (context, error, stack) => placeholder,
            );
          },
        ),
      ),
    );
  }
}
