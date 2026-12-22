import 'package:material_ui/material_ui.dart';

export 'room_invitation_desktop.dart';

class RoomInviteArt extends StatelessWidget {
  const RoomInviteArt({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _place(24, colors.secondaryContainer, colors.onSecondaryContainer),
            _place(43, colors.primary, colors.onPrimary),
            _place(17, colors.tertiaryContainer, colors.onTertiaryContainer),
          ],
        ),
      ),
    );
  }

  Widget _place(double height, Color base, Color foreground) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Column(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: base, shape: BoxShape.circle),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(Icons.person_rounded, size: 23, color: foreground),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 42,
          height: height,
          decoration: BoxDecoration(
            color: base,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
          alignment: Alignment.center,
          child: height > 30
              ? Icon(Icons.star_rounded, size: 20, color: foreground)
              : null,
        ),
      ],
    ),
  );
}
