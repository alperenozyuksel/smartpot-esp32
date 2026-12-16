import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartpot_app/data/remote_client.dart';

void main() {
  final key = 'a' * 64;
  final invite = RemoteInvite.parse('SP2.example123.$key')!;
  String sign(List<String> parts) => Hmac(
    sha256,
    utf8.encode(key),
  ).convert(utf8.encode(parts.join('\n'))).toString();
  test('invites allow only supported HTTPS origins', () {
    expect(invite.origin.host, 'example123.app.lhr.life');
    expect(
      RemoteInvite.parse('SP3.my-pot.my-account.$key')!.origin.origin,
      'https://my-pot.my-account.workers.dev',
    );
    expect(
      RemoteInvite.parse(' SP1.my-pot.$key ')!.origin.host,
      'my-pot.trycloudflare.com',
    );
    for (final bad in [
      'SP1.my-pot.abc',
      'SP2.example.com.$key',
      'SP2.foo@bar.$key',
      'http://test/',
      'SP3.example.$key',
      'SP3.example.account.com.$key',
      'SP3.example.account@other.$key',
    ]) {
      expect(RemoteInvite.parse(bad), isNull);
    }
  });
  test('signs the exact command and pins it to the gateway session', () async {
    final seen = <String>{};
    final client = RemoteClient(
      invite,
      transport: MockClient((req) async {
        final nonce = req.headers['X-Pot-Nonce']!;
        final time = req.headers['X-Pot-Time']!;
        expect(seen.add(nonce), isTrue);
        expect(req.followRedirects, isFalse);
        expect(req.headers.toString(), isNot(contains(key)));
        final get = req.method == 'GET';
        final session = get ? '' : 'active';
        expect(req.headers['X-Pot-Session'] ?? '', session);
        expect(
          req.headers['X-Pot-Proof'],
          sign(['${req.method} ${req.url.path}', time, nonce, session]),
        );
        final body = get ? '{"session":"active"}' : '{}';
        final status = get ? 200 : 202;
        return http.Response(
          body,
          status,
          headers: {
            'x-pot-reply': sign([nonce, '$status', body]),
          },
        );
      }),
    );
    addTearDown(client.close);
    expect(
      (await client.get(invite.origin.resolve('/api/reading'))).statusCode,
      200,
    );
    for (final path in ['/api/pump/start', '/api/pump/stop']) {
      expect((await client.post(invite.origin.resolve(path))).statusCode, 202);
    }
    await expectLater(
      client.get(Uri.parse('https://example.com/api/reading')),
      throwsFormatException,
    );
  });
  test('rejects a forged response', () async {
    final client = RemoteClient(
      invite,
      transport: MockClient((req) async => http.Response('{"pump":true}', 200)),
    );
    addTearDown(client.close);
    expect(
      (await client.get(invite.origin.resolve('/api/reading'))).statusCode,
      502,
    );
  });
}
