import 'dart:typed_data';

class StudyMaterial {
  const StudyMaterial({
    required this.id,
    required this.title,
    required this.size,
    this.driveId,
    this.owner,
    this.pendingId,
    this.linkManaged = false,
  });

  final String id, title;
  final int size;
  final String? driveId, owner, pendingId;
  final bool linkManaged;
}

class MaterialFriend {
  const MaterialFriend({required this.id, required this.name, this.photo});
  final String id, name;
  final String? photo;
}

abstract interface class MaterialFriends {
  Future<List<MaterialFriend>> accepted();
}

class SharedMaterial {
  const SharedMaterial({
    required this.id,
    required this.title,
    required this.size,
    required this.owner,
    required this.link,
  });

  final String id, title;
  final int size;
  final MaterialFriend owner;
  final Uri link;
}

abstract interface class MaterialServer {
  Future<List<SharedMaterial>> received();
  Future<Map<String, SentMaterial>> sent();
  Future<void> share(StudyMaterial item, Set<String> friends);
  Future<void> unshare(String id, String friend);
  Future<void> remove(String id);
}

typedef SentMaterial = ({String driveId, Set<String> friends});

abstract interface class MaterialStore {
  Stream<List<StudyMaterial>> watch();
  Future<StudyMaterial> get(String id);
  Future<Uint8List?> pdf(String id);
  Future<String> add(String title, Uint8List bytes);
  Future<void> pending(String id, String owner, String? fileId);
  Future<void> moved(String id, String fileId);
  Future<void> rename(String id, String title);
  Future<void> manageLink(String id, bool managed);
  Future<void> remove(String id);
}

class MaterialProblem implements Exception {
  const MaterialProblem(this.message);
  final String message;
}
