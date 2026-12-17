import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';

abstract interface class ManagedAccount {
  String? get socialUserId;
  DriveAuthorization get driveAuthorization;
  Future<Object?> socialRpc(String name, Map<String, dynamic> params);
  Future<void> deleteAccount();
}

AppAction<bool, bool> deleteAccountAction(ManagedAccount account) => AppAction(
  name: 'account.delete',
  validate: (confirmed) => confirmed
      ? const []
      : const [
          ValidationIssue(
            code: 'confirmation',
            message: 'Confirme a exclusão.',
          ),
        ],
  execute: (_) async {
    await account.deleteAccount();
    return const ActionSuccess(true);
  },
);
