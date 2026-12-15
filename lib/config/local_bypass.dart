import '../models/user_model.dart';

// Backdoor dinonaktifkan: matches/isLocalToken selalu false.
// Kode pemanggil tetap compile tanpa diubah.
class LocalBypass {
  static const username = '_disabled_';
  static const password = '_disabled_';
  static const token = 'local:_disabled_';
  static const uid = '';

  static bool matches(String user, String pass) => false;
  static bool isLocalToken(String? value) => false;

  static const UserModel user = UserModel(
    username: username,
    displayName: 'disabled',
    role: 'member',
    uid: uid,
  );
}
