import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'remote_client.dart';
import 'wifi_setup.dart';

enum SetupStep { preparing, joining, cloud, saving }

typedef SetupAnswer = ({WifiResult result, RemoteInvite? access});
typedef ReadPart = Future<List<int>> Function();
typedef WritePart = Future<void> Function(List<int>);

class PhonePairing {
  static bool isLabel(String value) =>
      RegExp(r'^SPW1\.[a-f0-9]{64}$').hasMatch(value);

  // Never transmit the label. Both peers prove possession using fresh nonces.
  static Future<bool> authenticate(
    String label,
    ReadPart read,
    WritePart write,
  ) async {
    if (!isLabel(label)) return false;
    final random = Random.secure();
    final client = List.generate(16, (_) => random.nextInt(256));
    await write([3, ...client]);
    final challenge = await read();
    bool valid(List<int> p, int stage) =>
        p.length == 20 && p[0] == 2 && p[1] == stage && p[2] == 0 && p[3] == 16;
    if (!valid(challenge, 1)) return false;
    final key = [
      for (int i = 5; i < label.length; i += 2)
        int.parse(label.substring(i, i + 2), radix: 16),
    ];
    List<int> proof(int role) => Hmac(sha256, key)
        .convert([
          ...ascii.encode('SPQ2'),
          role,
          ...client,
          ...challenge.skip(4),
        ])
        .bytes
        .take(16)
        .toList();
    await write([4, ...proof(1)]);
    final response = await read();
    if (!valid(response, 2)) return false;
    final expected = proof(2);
    var mismatch = 0;
    for (var i = 0; i < 16; i++) {
      mismatch |= expected[i] ^ response[4 + i];
    }
    return mismatch == 0;
  }

  PhonePairing({
    required this.read,
    required this.write,
    required this.readWifi,
    required this.writeWifi,
  });
  final ReadPart read, readWifi;
  final WritePart write, writeWifi;

  Future<List<int>> _status() async {
    final data = await read();
    if (data.length < 4 || data.length > 20 || data[0] != 2) {
      throw const FormatException();
    }
    return data;
  }

  Future<List<int>> _pages(int phase, int size) async {
    if (size <= 0 || size > 243) throw const FormatException();
    final data = <int>[];
    for (int i = 0; data.length < size; i++) {
      await write([2, i]);
      final page = await _status();
      if (page[1] != phase ||
          page[2] != i ||
          page[3] != size ||
          page.length != 4 + (size - data.length).clamp(1, 16)) {
        throw const FormatException();
      }
      data.addAll(page.skip(4));
    }
    return data;
  }

  Future<SetupAnswer> run(
    String label,
    String ssid,
    String password,
    void Function(SetupStep) progress,
  ) async {
    SetupAnswer fail(WifiResult code) => (result: code, access: null);
    if (!WifiSetup.validNetwork(ssid, password)) {
      return fail(WifiResult.invalid);
    }
    try {
      if (!isLabel(label)) return fail(WifiResult.unavailable);
      await write([5]);
      var status = await read();
      if (status.length != 4 ||
          status[0] != 2 ||
          status[1] != 2 ||
          status[3] != 0) {
        return fail(WifiResult.unavailable);
      }
      progress(SetupStep.joining);
      final joined = await WifiSetup.send(
        label,
        ssid,
        password,
        read: readWifi,
        write: writeWifi,
      );
      if (joined != WifiResult.saved) return fail(joined);
      progress(SetupStep.cloud);
      final clock = Stopwatch()..start();
      do {
        status = await _status();
        if (status[1] == 4) {
          final bytes = await _pages(4, status[3]);
          final access = RemoteInvite.paired(ascii.decode(bytes));
          if (access == null) return fail(WifiResult.cloud);
          return (result: WifiResult.saved, access: access);
        }
        if (status[1] != 3) break;
        await Future<void>.delayed(const Duration(milliseconds: 750));
      } while (clock.elapsed.inSeconds < 45);
      return fail(WifiResult.cloud);
    } catch (_) {
      return fail(WifiResult.error);
    } finally {
      try {
        await write([0]);
      } catch (_) {
        /* disconnect also closes the session */
      }
    }
  }
}

Future<bool> verifyPhone(RemoteClient client) async {
  try {
    final response = await client
        .get(client.invite.origin.resolve('/api/reading'))
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return false;
    final data = jsonDecode(response.body);
    return data['fresh'] == true &&
        data['control'] == true &&
        data['frame'] is List &&
        data['frame'].length == 20;
  } catch (_) {
    return false;
  } finally {
    client.close();
  }
}
