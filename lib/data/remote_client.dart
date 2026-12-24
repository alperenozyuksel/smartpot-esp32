import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Guest invitations are session-only. Phone access is stored by PhoneStore.
final class RemoteInvite {
  RemoteInvite._(this.origin, this._key, [this.phoneId]);
  final String? phoneId;

  static RemoteInvite? paired(String data) {
    final match = RegExp(
      r'^([a-z0-9-]{1,63}\.[a-z0-9-]{1,63}\.workers\.dev)\|([0-9a-f]{32})\|([0-9a-f]{64})$',
    ).firstMatch(data);
    if (match == null) return null;
    return RemoteInvite._(Uri.https(match[1]!), match[3]!, match[2]!);
  }

  String get phoneRecord {
    if (phoneId == null) throw StateError('Guest access cannot be saved');
    return '${origin.host}|$phoneId|$_key';
  }

  final Uri origin;
  final String _key;

  static RemoteInvite? parse(String input) {
    final cloud = RegExp(
      r'^SP3\.([a-z0-9-]{1,63}\.[a-z0-9-]{1,63})\.([a-f0-9]{64})$',
    ).firstMatch(input.trim());
    if (cloud != null) {
      return RemoteInvite._(Uri.https('${cloud[1]}.workers.dev'), cloud[2]!);
    }
    final match = RegExp(
      r'^SP([12])\.([a-z0-9][a-z0-9-]{1,61}[a-z0-9])\.([0-9a-f]{64})$',
    ).firstMatch(input.trim());
    if (match == null) return null;
    final domain = match[1] == '1' ? 'trycloudflare.com' : 'app.lhr.life';
    return RemoteInvite._(Uri.https('${match[2]}.$domain'), match[3]!);
  }

  String _sign(String text) =>
      Hmac(sha256, utf8.encode(_key)).convert(utf8.encode(text)).toString();
}

class RemoteClient extends http.BaseClient {
  RemoteClient(this.invite, {http.Client? transport})
    : _inner = transport ?? http.Client();
  final RemoteInvite invite;
  final http.Client _inner;
  final _rng = Random.secure();
  String _session = '';

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final route = '${request.method} ${request.url.path}';
    if (request.url.origin != invite.origin.origin ||
        request.url.hasQuery ||
        !const {
          'GET /api/reading',
          'POST /api/pump/start',
          'POST /api/pump/stop',
        }.contains(route)) {
      throw const FormatException('Invalid route');
    }
    request.followRedirects = false;
    final at = DateTime.now().millisecondsSinceEpoch.toString();
    final nonce = List.generate(
      16,
      (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final session = request.method == 'GET' ? '' : _session;
    request.headers.remove('X-SmartPot-Control');
    request.headers.addAll({
      if (invite.phoneId != null) 'X-Pot-Phone': invite.phoneId!,
      'X-Pot-Time': at,
      'X-Pot-Nonce': nonce,
      if (session.isNotEmpty) 'X-Pot-Session': session,
      'X-Pot-Proof': invite._sign([route, at, nonce, session].join('\n')),
    });
    final r = await _inner.send(request);
    final body = <int>[];
    await for (final chunk in r.stream) {
      if (body.length + chunk.length > 4096) {
        throw const FormatException('Response too large');
      }
      body.addAll(chunk);
    }
    final text = utf8.decode(body);
    if (r.headers['x-pot-reply'] !=
        invite._sign([nonce, r.statusCode, text].join('\n'))) {
      return http.StreamedResponse(
        const Stream.empty(),
        r.statusCode == 401 ? 401 : 502,
      );
    }
    if (request.method == 'GET' && r.statusCode == 200) {
      final j = jsonDecode(text) as Map<String, dynamic>;
      _session = j['session'] as String? ?? '';
    }
    return http.StreamedResponse(Stream.value(body), r.statusCode);
  }

  @override
  void close() => _inner.close();
}
