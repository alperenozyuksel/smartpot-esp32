import 'dart:convert';

import 'remote_client.dart';
import 'wifi_setup.dart';

enum SetupStep { preparing, confirm, joining, cloud, saving }

typedef SetupAnswer = ({WifiResult result, RemoteInvite? access});
typedef ReadPart = Future<List<int>> Function();
typedef WritePart = Future<void> Function(List<int>);

class PhonePairing {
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
    if (data.length < 4 || data.length > 20 || data[0] != 1) {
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
    String ssid,
    String password,
    void Function(SetupStep) progress,
  ) async {
    SetupAnswer fail(WifiResult code) => (result: code, access: null);
    if (!WifiSetup.validNetwork(ssid, password)) {
      return fail(WifiResult.invalid);
    }
    try {
      // Acknowledge the new GATT service before ever showing BOOT instructions.
      await write([1]);
      var status = await _status();
      if (status[1] != 1) return fail(WifiResult.unavailable);
      final clock = Stopwatch()..start();
      progress(SetupStep.confirm);
      while (status[1] == 1 && clock.elapsed.inSeconds < 35) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        status = await _status();
      }
      if (status[1] != 2 || status[3] != 32) return fail(WifiResult.timeout);
      progress(SetupStep.joining);
      final temp = await _pages(2, 32);
      final key = temp.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      temp.fillRange(0, temp.length, 0);
      final joined = await WifiSetup.send(
        'SPW1.$key',
        ssid,
        password,
        read: readWifi,
        write: writeWifi,
      );
      if (joined != WifiResult.saved) return fail(joined);
      progress(SetupStep.cloud);
      clock.reset();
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
