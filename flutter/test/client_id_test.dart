import 'package:flutter_test/flutter_test.dart';
import 'package:telybot/src/client_id.dart';

void main() {
  group('isValidClientId', () {
    test('accepts the shortest and longest ids the platform issues', () {
      expect(isValidClientId('tb_live_0123abcd'), isTrue); // 8 hex
      expect(isValidClientId('tb_live_${'a' * 48}'), isTrue); // 48 hex
      expect(isValidClientId('tb_live_00000000'), isTrue);
      expect(isValidClientId('tb_live_deadbeef1234'), isTrue);
    });

    test('rejects ids outside the 8-48 hex range', () {
      expect(isValidClientId('tb_live_0123abc'), isFalse); // 7
      expect(isValidClientId('tb_live_${'a' * 49}'), isFalse); // 49
      expect(isValidClientId('tb_live_'), isFalse);
    });

    test('rejects anything that is not lowercase hex', () {
      expect(isValidClientId('tb_live_0123ABCD'), isFalse);
      // The old prefix: every key was renamed to tb_live_.
      expect(isValidClientId('kb_live_0123abcd'), isFalse);
      expect(isValidClientId('tb_live_0123abcg'), isFalse);
      expect(isValidClientId('tb_live_0123-abc'), isFalse);
    });

    test('rejects other prefixes', () {
      expect(isValidClientId('kb_test_0123abcd'), isFalse);
      expect(isValidClientId('live_0123abcd'), isFalse);
      expect(isValidClientId('0123abcd'), isFalse);
      expect(isValidClientId(''), isFalse);
    });

    test('rejects copy-paste damage rather than repairing it', () {
      // Trimming here would mean the same pasted string works on Flutter and
      // fails on iOS, so the whitespace has to be reported, not absorbed.
      expect(isValidClientId(' tb_live_0123abcd'), isFalse);
      expect(isValidClientId('tb_live_0123abcd '), isFalse);
      expect(isValidClientId('tb_live_0123abcd\n'), isFalse);
    });

    test('rejects an id carrying extra path', () {
      // Otherwise this would be appended raw to the chat URL.
      expect(isValidClientId('tb_live_0123abcd/../admin'), isFalse);
      expect(isValidClientId('tb_live_0123abcd?debug=1'), isFalse);
    });
  });

  group('validateClientId', () {
    test('returns the id untouched when it is valid', () {
      expect(validateClientId('tb_live_0123abcd'), 'tb_live_0123abcd');
    });

    test('throws with the offending value in the message', () {
      expect(
        () => validateClientId('tb_live_nope'),
        throwsA(
          isA<TelyBotConfigError>().having(
            (TelyBotConfigError e) => e.toString(),
            'toString',
            contains('tb_live_nope'),
          ),
        ),
      );
    });
  });

  group('buildChatUrl', () {
    test('defaults to the hosted platform', () {
      expect(
        buildChatUrl(clientId: 'tb_live_0123abcd').toString(),
        'https://telybot.com/chat/tb_live_0123abcd',
      );
    });

    test('tolerates trailing slashes in baseUrl', () {
      expect(
        buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: 'https://telybot.com/',
        ).toString(),
        'https://telybot.com/chat/tb_live_0123abcd',
      );
      expect(
        buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: 'https://telybot.com//',
        ).toString(),
        'https://telybot.com/chat/tb_live_0123abcd',
      );
    });

    test('keeps a host and port for staging', () {
      // 10.0.2.2 is the host machine as seen from the Android emulator.
      expect(
        buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: 'http://10.0.2.2:8080',
        ).toString(),
        'http://10.0.2.2:8080/chat/tb_live_0123abcd',
      );
    });

    test('keeps a path prefix for a self-hosted install', () {
      expect(
        buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: 'https://acme.example/support/',
        ).toString(),
        'https://acme.example/support/chat/tb_live_0123abcd',
      );
    });

    test('survives whitespace around a pasted baseUrl', () {
      expect(
        buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: '  https://telybot.com  ',
        ).toString(),
        'https://telybot.com/chat/tb_live_0123abcd',
      );
    });

    test('rejects a bad client id before it can reach a URL', () {
      expect(
        () => buildChatUrl(clientId: 'tb_live_BAD'),
        throwsA(isA<TelyBotConfigError>()),
      );
    });

    test('rejects a baseUrl no WebView could load', () {
      for (final String bad in <String>[
        'telybot.com', // no scheme
        'ftp://telybot.com',
        'file:///tmp/chat.html',
        'https://',
        '',
      ]) {
        expect(
          () => buildChatUrl(clientId: 'tb_live_0123abcd', baseUrl: bad),
          throwsA(isA<TelyBotConfigError>()),
          reason: 'expected "$bad" to be rejected',
        );
      }
    });

    test('rejects a baseUrl whose query or fragment would be dropped', () {
      expect(
        () => buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: 'https://telybot.com?env=staging',
        ),
        throwsA(isA<TelyBotConfigError>()),
      );
      expect(
        () => buildChatUrl(
          clientId: 'tb_live_0123abcd',
          baseUrl: 'https://telybot.com#top',
        ),
        throwsA(isA<TelyBotConfigError>()),
      );
    });
  });

  group('staysInChat', () {
    final Uri chat = buildChatUrl(clientId: 'tb_live_0123abcd');

    test('the chat page itself, and its query or fragment, stay', () {
      expect(staysInChat(Uri.parse('https://telybot.com/chat/tb_live_0123abcd'), chat), isTrue);
      expect(staysInChat(Uri.parse('https://telybot.com/chat/tb_live_0123abcd?preview=a.b'), chat), isTrue);
      expect(staysInChat(Uri.parse('https://telybot.com/chat/tb_live_0123abcd#top'), chat), isTrue);
      // An explicit default port is still the same place.
      expect(staysInChat(Uri.parse('https://telybot.com:443/chat/tb_live_0123abcd'), chat), isTrue);
      // Host case is not part of the identity of a host.
      expect(staysInChat(Uri.parse('https://TELYBOT.COM/chat/tb_live_0123abcd'), chat), isTrue);
    });

    test('the real Powered by Telybot link leaves', () {
      // The whole reason this check compares PATHS. The widget builds this
      // link from its own script origin, so on the default deployment it is
      // the SAME ORIGIN as the chat — an origin comparison says "ours", the
      // WebView navigates in place, and the conversation is gone.
      //
      // The earlier version of this test asserted against another site's address,
      // which is not the link the widget renders. It passed while the bug was
      // live.
      expect(staysInChat(Uri.parse('https://telybot.com/'), chat), isFalse);
      expect(staysInChat(Uri.parse('https://telybot.com/pricing'), chat), isFalse);
      expect(staysInChat(Uri.parse('https://telybot.com/docs/quickstart'), chat), isFalse);
    });

    test('another bot on the same host leaves', () {
      expect(staysInChat(Uri.parse('https://telybot.com/chat/tb_live_ffffffff'), chat), isFalse);
    });

    test('a path that merely starts with the chat path leaves', () {
      expect(staysInChat(Uri.parse('https://telybot.com/chat/tb_live_0123abcdEXTRA'), chat), isFalse);
    });

    test('look-alike origins leave', () {
      expect(staysInChat(Uri.parse('http://telybot.com/chat/tb_live_0123abcd'), chat), isFalse);
      expect(staysInChat(Uri.parse('https://telybot.com.evil.example/chat/tb_live_0123abcd'), chat), isFalse);
      expect(staysInChat(Uri.parse('https://telybot.com:8443/chat/tb_live_0123abcd'), chat), isFalse);
    });

    test('non-web and relative targets leave', () {
      expect(staysInChat(Uri.parse('mailto:owner@example.com'), chat), isFalse);
      expect(staysInChat(Uri.parse('tel:+919876543210'), chat), isFalse);
      expect(staysInChat(Uri.parse('/chat/tb_live_0123abcd'), chat), isFalse);
    });

    test('compares against whichever baseUrl was configured', () {
      final Uri staging = buildChatUrl(
        clientId: 'tb_live_0123abcd',
        baseUrl: 'http://10.0.2.2:8080',
      );
      expect(staysInChat(Uri.parse('http://10.0.2.2:8080/chat/tb_live_0123abcd'), staging), isTrue);
      expect(staysInChat(Uri.parse('http://10.0.2.2:8080/marketing'), staging), isFalse);
      expect(staysInChat(Uri.parse('https://telybot.com/chat/tb_live_0123abcd'), staging), isFalse);
    });
  });

  group('isInternalScheme', () {
    test('names only the schemes the WebView uses on its own', () {
      expect(isInternalScheme('about'), isTrue);
      expect(isInternalScheme('data'), isTrue);
      expect(isInternalScheme('blob'), isTrue);
      expect(isInternalScheme('javascript'), isTrue);
      expect(isInternalScheme('JavaScript'), isTrue);
    });

    test('leaves links a person could follow to the host app', () {
      expect(isInternalScheme('https'), isFalse);
      expect(isInternalScheme('mailto'), isFalse);
      expect(isInternalScheme('tel'), isFalse);
      expect(isInternalScheme('whatsapp'), isFalse);
      expect(isInternalScheme('upi'), isFalse);
    });
  });
  group('isExternalScheme', () {
    test('hands out only the schemes the contract lists', () {
      for (final String ok in <String>[
        'http',
        'https',
        'HTTPS',
        'mailto',
        'tel',
        'sms',
        'whatsapp',
        'upi',
        'geo',
        'maps'
      ]) {
        expect(isExternalScheme(ok), isTrue, reason: ok);
      }
      for (final String no in <String>[
        'intent',
        'market',
        'fb',
        'myapp',
        'file',
        'content',
        'javascript',
        'data',
        'about',
        ''
      ]) {
        expect(isExternalScheme(no), isFalse, reason: no);
      }
    });
  });

  group('http:// only on the developer\'s own network', () {
    const String id = 'tb_live_0123abcd';
    bool accepts(String base) {
      try {
        buildChatUrl(clientId: id, baseUrl: base);
        return true;
      } on TelyBotConfigError {
        return false;
      }
    }

    test('local, private and link-local hosts may use http', () {
      for (final String base in <String>[
        'http://localhost:3000',
        'http://dev.localhost',
        'http://macbook.local:3000',
        'http://127.0.0.1:3000',
        'http://10.0.2.2:8080',
        'http://172.16.0.4',
        'http://172.31.255.1',
        'http://192.168.1.5:3000',
        'http://169.254.10.1',
        'http://[::1]:3000',
        'http://[fd12::1]',
        'https://example.com',
      ]) {
        expect(accepts(base), isTrue, reason: base);
      }
    });

    test('any other host must be https', () {
      for (final String base in <String>[
        'http://example.com',
        'http://telybot.com',
        'http://172.32.0.1',
        'http://8.8.8.8',
        'http://127.0.0.1.example.com',
        'http://localhost.example.com',
        'http://[2001:db8::1]',
        // A WebView reads a leading zero as octal: these are 8.1.1.1 and 172.14.0.1.
        'http://010.1.1.1',
        'http://172.016.0.1',
        'http://0127.0.0.1',
      ]) {
        expect(accepts(base), isFalse, reason: base);
      }
    });
  });
}
