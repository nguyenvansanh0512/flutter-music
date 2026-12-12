import 'package:flutter/material.dart';
import 'package:spotify/presentation/catalog/catalog_pages.dart';

class SearchBarWidget extends StatelessWidget {
  const SearchBarWidget({super.key});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(16),
      child: OutlinedButton.icon(
          icon: const Icon(Icons.search),
          label: const Text('Search songs, artists and albums'),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const UnifiedSearchPage()))));
}
