import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the key record is kept. Tests use one in memory.
abstract class KeyStore {
  Future<String?> read();
  Future<void> write(String record);
  Future<void> delete();
}

/// The system's password store. On a Mac the record is first encrypted with the Secure Enclave
/// (see KeyVault.swift); on Windows the store encrypts it for the signed-in user.
class SystemKeyStore implements KeyStore {
  const SystemKeyStore({this.name = 'eosyn.ai.key'});

  final String name;

  static const _sealed = 'se1:';
  static const _vault = MethodChannel('eosyn/vault');
  // The login keychain works for every build; the newer one needs a paid developer signature.
  static const _storage = FlutterSecureStorage(mOptions: MacOsOptions(usesDataProtectionKeychain: false));

  @override
  Future<String?> read() async {
    final saved = await _storage.read(key: name);
    if (saved == null || !saved.startsWith(_sealed)) return saved;
    return _vault.invokeMethod<String>('open', saved.substring(_sealed.length));
  }

  @override
  Future<void> write(String record) async {
    // An error here stops the save; the key is never stored with less protection than the Mac offers.
    final sealed = defaultTargetPlatform == TargetPlatform.macOS ? await _vault.invokeMethod<String>('seal', record) : null;
    await _storage.write(key: name, value: sealed == null ? record : '$_sealed$sealed');
  }

  @override
  Future<void> delete() => _storage.delete(key: name);
}
