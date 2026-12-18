import 'package:material_ui/material_ui.dart';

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
        child: Text(displayName(person).characters.first.toUpperCase()),
      ),
    );
  }
}
