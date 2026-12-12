import 'package:flutter/material.dart';
import 'package:spotify/domain/entities/catalog.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';

class GenreListTab extends StatelessWidget {
  const GenreListTab({super.key});
  @override
  Widget build(BuildContext context) =>
      const CatalogFeed(query: CatalogQuery(kind: CatalogKind.genres));
}
