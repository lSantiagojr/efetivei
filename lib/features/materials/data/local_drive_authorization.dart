import '../../../core/drive/drive_client.dart';

class LocalDriveAuthorization implements DriveAuthorization {
  const LocalDriveAuthorization();
  @override
  bool get connected => false;
  @override
  String? get ownerId => null;
  @override
  Future<void> connect() async =>
      throw const DriveFailure(DriveIssue.unavailable);
  @override
  Future<void> disconnect() async {}
  @override
  Future<String> token({String? rejected}) async =>
      throw const DriveFailure(DriveIssue.unavailable);
}
