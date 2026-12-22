import 'package:material_ui/material_ui.dart';

import '../../../app/layout/breakpoints.dart';
import '../../friends/domain/social.dart';

String displayName(Json p) {
  final name = (p['name'] as String?)?.trim() ?? '';
  return name.isEmpty ? 'Estudante' : name;
}

class RoomAvatar extends StatelessWidget {
  const RoomAvatar(this.person, {super.key, this.radius = 23});
  final Json person;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final url = person['photo'] as String?;
    final photo = url != null && url.startsWith('https://')
        ? NetworkImage(url)
        : null;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        foregroundImage: photo,
        onForegroundImageError: photo == null ? null : (_, _) {},
        child: Text(
          isDesktop(context)
              ? displayName(person)
                    .split(RegExp(r'\s+'))
                    .take(2)
                    .map((word) => word.characters.first.toUpperCase())
                    .join()
              : displayName(person).characters.first.toUpperCase(),
        ),
      ),
    );
  }
}
