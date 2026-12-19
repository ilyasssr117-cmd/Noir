import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'services/storage_service.dart';
import 'widgets/state_views.dart';
import 'widgets/video_grid.dart';

/// Albums/collections (idea parity): user-made lists of videos.
class CollectionsPage extends StatelessWidget {
  const CollectionsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Collections'), actions: [
        IconButton(icon: const Icon(CupertinoIcons.add), onPressed: () async {
          final ctrl = TextEditingController();
          final name = await showCupertinoDialog<String>(context: context, builder: (_) =>
            CupertinoAlertDialog(title: const Text('New collection'),
              content: CupertinoTextField(controller: ctrl, placeholder: 'Name'),
              actions: [
                CupertinoDialogAction(child: const Text('Cancel'),
                    onPressed: () => Navigator.pop(context)),
                CupertinoDialogAction(isDefaultAction: true, child: const Text('Create'),
                    onPressed: () => Navigator.pop(context, ctrl.text)),
              ]));
          if (name != null) store.createCollection(name);
        }),
      ]),
      body: ListenableBuilder(listenable: store, builder: (_, __) {
        if (store.collections.isEmpty) {
          return const EmptyView(icon: CupertinoIcons.collections,
              title: 'No collections', message: 'Create one and add videos to it.');
        }
        final names = store.collections.keys.toList();
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 120),
          itemCount: names.length,
          itemBuilder: (_, i) {
            final name = names[i];
            final items = store.collections[name]!;
            return ListTile(
              leading: Icon(CupertinoIcons.folder_fill, color: AppColors.accentForeground),
              title: Text(name, style: AppText.label),
              subtitle: Text('${items.length} videos', style: AppText.body),
              trailing: IconButton(icon: const Icon(CupertinoIcons.trash),
                  onPressed: () => store.deleteCollection(name)),
              onTap: () => Navigator.of(context).push(adaptivePageRoute(context,
                  builder: (_) => Scaffold(
                    backgroundColor: AppColors.background,
                    appBar: AppBar(title: Text(name)),
                    body: items.isEmpty
                        ? const EmptyView(icon: CupertinoIcons.folder, title: 'Empty collection')
                        : VideoGrid(videos: items, bottomPadding: 40)))),
            );
          },
        );
      }),
    );
  }
}
