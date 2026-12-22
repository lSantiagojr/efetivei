import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/layout/desktop_split.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';

class MaterialLayout extends StatelessWidget {
  const MaterialLayout({
    super.key,
    required this.title,
    required this.children,
    this.status,
    this.desktopLibrary = false,
    this.desktopSplitAt,
  });
  final String title;
  final List<Widget> children;
  final String? status;
  final bool desktopLibrary;
  final int? desktopSplitAt;

  @override
  Widget build(BuildContext context) => isDesktop(context)
      ? Scaffold(
          body: DesktopPage(title: title, body: _desktop(context)),
        )
      : Scaffold(
          appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    RitmoTokens.pageInset,
                    12,
                    RitmoTokens.pageInset,
                    28,
                  ),
                  children: [
                    if (status != null) ...[
                      Semantics(liveRegion: true, child: Text(status!)),
                      const SizedBox(height: 12),
                    ],
                    for (final (index, child) in children.indexed) ...[
                      if (index > 0) const SizedBox(height: 12),
                      child,
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
  Widget _desktop(BuildContext context) {
    final gap = RitmoTokens.sectionGap;
    Widget stack(List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: item,
          ),
      ],
    );
    return ListView(
      children: [
        if (status != null) Semantics(liveRegion: true, child: Text(status!)),
        if (desktopLibrary && children.length >= 3) ...[
          DesktopSplit(leading: children[0], trailing: children[1]),
          SizedBox(height: gap),
          children[2],
          SizedBox(height: gap),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - gap * 2) / 3;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final item in children.skip(3))
                    SizedBox(width: width, child: item),
                ],
              );
            },
          ),
        ] else if (desktopSplitAt case final split?)
          DesktopSplit(
            leading: stack(children.take(split).toList()),
            trailing: stack(children.skip(split).toList()),
          )
        else
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: stack(children),
            ),
          ),
      ],
    );
  }
}
