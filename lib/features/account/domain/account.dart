import '../../../core/actions/actions.dart';

enum LoginStep { google, send, verify, logout }

typedef LoginRequest = ({LoginStep step, String email, String code});

abstract interface class Account {
  bool get googleEnabled;
  bool get codeEnabled;
  String? get email;

  /// Nome e foto vêm do provedor (Google). Ficam só na sessão do aparelho.
  String? get name;
  String? get photoUrl;
  Stream<String?> get changes;
  Future<void> submit(LoginRequest request);
}

bool validCloud(String url, String key) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      uri.path.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      RegExp(r'^sb_publishable_[a-zA-Z0-9_-]+$').hasMatch(key);
}

AppAction<LoginRequest, bool> loginAction(Account account) => AppAction(
  name: 'account.login',
  validate: (r) {
    if (r.step == LoginStep.send || r.step == LoginStep.verify) {
      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(r.email) ||
          (r.step == LoginStep.verify &&
              !RegExp(r'^\d{6,10}$').hasMatch(r.code))) {
        return const [
          ValidationIssue(
            code: 'invalid',
            message: 'Confira o e-mail e o código.',
          ),
        ];
      }
    }
    return const [];
  },
  execute: (r) async {
    await account.submit(r);
    return const ActionSuccess(true);
  },
);
