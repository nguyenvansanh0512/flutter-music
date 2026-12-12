import 'package:flutter/material.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';

class ArtistListTab extends StatelessWidget {
  const ArtistListTab({super.key});
  @override
  Widget build(BuildContext context) =>
      const CatalogFeed(query: CatalogQuery(kind: CatalogKind.artists));
}
