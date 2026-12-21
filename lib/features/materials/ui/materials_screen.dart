import '../../../app/layout/desktop_navigation.dart';
import '../../../app/layout/breakpoints.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/icon_badge.dart';
import '../../../app/widgets/option_tile.dart';
import '../domain/material.dart';
import 'add_material_screen.dart';
import 'material_detail_screen.dart';
import 'material_layout.dart';
import 'material_providers.dart';
import 'shared_materials_screen.dart';

class MaterialsScreen extends ConsumerWidget {
  const MaterialsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.watch(materialActionsProvider);
    final friends = ref.watch(materialFriendsProvider);
    ref.watch(materialSessionProvider);
    if (actions == null) {
      return const MaterialLayout(
        title: 'Materiais',
        children: [Text('A biblioteca está indisponível.')],
      );
    }
    final theme = Theme.of(context);
    void open(Widget screen) {
      if (isDesktop(context)) {
        DesktopNavigation.push<void>(context, screen);
      } else {
        Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => screen));
      }
    }

    return StreamBuilder<List<StudyMaterial>>(
      key: ValueKey(actions.ownerId),
      stream: actions.watch(),
      builder: (context, snapshot) => MaterialLayout(
        title: 'Materiais',
        desktopLibrary: true,
        children: [
          AppPanel(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ExcludeSemantics(
                    child: SizedBox(
                      width: 60,
                      height: 54,
                      child: Stack(
                        children: [
                          PositionedDirectional(
                            start: 0,
                            bottom: 0,
                            child: IconBadge(
                              Icons.terrain,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          PositionedDirectional(
                            end: 0,
                            top: 0,
                            child: Icon(
                              Icons.outlined_flag,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Minha biblioteca', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                const Text(
                  'Guarde PDFs para acompanhar sua trilha de estudos.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => open(AddMaterialScreen(actions: actions)),
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar PDF'),
                ),
              ],
            ),
          ),
          OptionTile(
            leading: const Icon(Icons.inbox_outlined),
            onTap: () => open(SharedMaterialsScreen(actions: actions)),
            child: const Text('Compartilhados comigo'),
          ),
          Text('Meus PDFs', style: theme.textTheme.titleLarge),
          if (snapshot.hasError)
            const Text('Não foi possível carregar a biblioteca.')
          else if (!snapshot.hasData)
            const LinearProgressIndicator(
              semanticsLabel: 'Carregando biblioteca',
            )
          else if (snapshot.data!.isEmpty)
            const Text('Nenhum PDF adicionado.')
          else
            for (final item in snapshot.data!)
              if (isDesktop(context))
                AppPanel(
                  margin: EdgeInsets.zero,
                  onTap: () => open(
                    MaterialDetailScreen(
                      actions: actions,
                      initial: item,
                      friends: friends,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconBadge(
                        Icons.picture_as_pdf_outlined,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(item.title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        item.driveId != null
                            ? 'Meu Drive'
                            : item.pendingId != null
                            ? 'Só neste dispositivo · envio pendente'
                            : 'Só neste dispositivo',
                      ),
                    ],
                  ),
                )
              else
                OptionTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  onTap: () => open(
                    MaterialDetailScreen(
                      actions: actions,
                      initial: item,
                      friends: friends,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title, style: theme.textTheme.titleMedium),
                      Text(
                        item.driveId != null
                            ? 'Meu Drive'
                            : item.pendingId != null
                            ? 'Só neste celular · envio pendente'
                            : 'Só neste celular',
                      ),
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}
