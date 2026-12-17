import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import '../../materials/domain/material.dart';
import '../../materials/domain/material_actions.dart';

abstract interface class ManagedAccount {
  String? get socialUserId;
  DriveAuthorization get driveAuthorization;
  Future<Object?> socialRpc(String name, Map<String, dynamic> params);
  Future<void> deleteAccount();
}

AppAction<bool, bool> deleteAccountAction(
  ManagedAccount account,
  MaterialActions materials, {
  bool allowPublicLinks = false,
}) => AppAction(
  name: 'account.delete',
  validate: (confirmed) => confirmed
      ? const []
      : const [
          ValidationIssue(
            code: 'confirmation',
            message: 'Confirme a exclusão.',
          ),
        ],
  execute: (_) {
    final user = account.socialUserId;
    return materials.deleteAccount.run((
      allowPublicLinks: allowPublicLinks,
      delete: () async {
        if (user == null || account.socialUserId != user) {
          throw const MaterialProblem('A conta mudou. Tente novamente.');
        }
        await account.deleteAccount();
      },
    ));
  },
);
