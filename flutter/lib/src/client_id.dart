/// Configuration parsing for the Telybot chat.
///
/// Deliberately free of any `dart:ui` or Flutter import: every rule that
/// decides which URL a customer is shown lives here, so it can be tested on
/// the Dart VM without a device in the loop.
library;

/// Where the hosted chat lives unless the integrator says otherwise.
const String kTelyBotDefaultBaseUrl = 'https://telybot.com';

/// `tb_live_` followed by 8-48 lowercase hex characters.
///
/// Anchored at both ends, and Dart's `$` (ECMAScript semantics, no multiline)
/// will not forgive a trailing newline — a client id pasted out of a terminal
/// with a stray newline is a different string and must be reported as one.
final RegExp _clientIdPattern = RegExp(r'^tb_live_[0-9a-f]{8,48}$');

/// Thrown at `TelyBot.init` when the client id or base URL cannot possibly
/// address a chat.
///
/// This fires during integration, on the developer's machine, on the first
/// run — which is the only time it is cheap to fix. The alternative is a
/// customer tapping the chat button and getting a 404 page.
class TelyBotConfigError extends ArgumentError {
  /// Creates the error with a message aimed at whoever wired up the SDK.
  TelyBotConfigError(super.message);

  @override
  String toString() => 'TelyBotConfigError: $message';
}

/// Whether [clientId] has the shape the platform issues.
///
/// Shape only. It says nothing about whether the id exists or is enabled —
/// only the server knows that.
bool isValidClientId(String clientId) => _clientIdPattern.hasMatch(clientId);

/// Returns [clientId] unchanged, or throws [TelyBotConfigError].
///
/// Nothing is trimmed or lower-cased on the way through. Quietly repairing an
/// id here would mean the same string that works on Flutter fails on iOS and
/// Android, and the integrator would have to discover that per platform.
String validateClientId(String clientId) {
  if (isValidClientId(clientId)) {
    return clientId;
  }
  throw TelyBotConfigError(
    'Not a Telybot client id: "$clientId". Expected tb_live_ followed by 8-48 '
    'lowercase hex characters, exactly as shown under Install in the Telybot '
    'dashboard (watch for a copied space, newline or capital letter).',
  );
}

/// Parses [baseUrl] into an origin the chat can be loaded from.
///
/// Throws [TelyBotConfigError] for anything that cannot host a page: a bare
/// host with no scheme, a scheme no WebView will load, an empty host, or a
/// URL carrying a query or fragment (those would be dropped when the chat
/// path is appended, so accepting them would silently ignore what was asked).
Uri normalizeBaseUrl(String baseUrl) {
  final Uri? parsed = Uri.tryParse(baseUrl.trim());
  if (parsed == null) {
    throw TelyBotConfigError('baseUrl is not a URL: "$baseUrl".');
  }
  if (parsed.scheme != 'https' && parsed.scheme != 'http') {
    throw TelyBotConfigError(
      'baseUrl must start with https:// (http:// is allowed for a server on '
      'your own network only). Got: "$baseUrl".',
    );
  }
  if (parsed.host.isEmpty) {
    throw TelyBotConfigError('baseUrl has no host: "$baseUrl".');
  }
  // Plain http only for a server on the developer's own network: in a
  // released app it would carry the customer's messages in the clear
  // (CONTRACT.md, "The URL every SDK opens").
  if (parsed.scheme == 'http' && !isLocalHost(parsed.host)) {
    throw TelyBotConfigError(
      'baseUrl: http:// is only for a server on your own network (localhost, '
      'a private address). Use https://${parsed.host}. Got: "$baseUrl".',
    );
  }
  if (parsed.hasQuery || parsed.hasFragment) {
    throw TelyBotConfigError(
      'baseUrl must be an origin, optionally with a path prefix — no query '
      'string and no #fragment. Got: "$baseUrl".',
    );
  }
  return parsed;
}

/// Builds `{baseUrl}/chat/{clientId}`, validating both halves first.
///
/// A path prefix in [baseUrl] is kept, so a self-hosted install mounted at
/// `https://acme.example/support` still resolves to
/// `https://acme.example/support/chat/tb_live_...`.
Uri buildChatUrl({
  required String clientId,
  String baseUrl = kTelyBotDefaultBaseUrl,
}) {
  final String id = validateClientId(clientId);
  final Uri base = normalizeBaseUrl(baseUrl);
  final List<String> segments = <String>[
    // Empty segments come from a trailing slash or a doubled one; leaving them
    // in would produce `//chat/` and a 404 on strict servers.
    ...base.pathSegments.where((String segment) => segment.isNotEmpty),
    'chat',
    id,
  ];
  return Uri(
    scheme: base.scheme,
    userInfo: base.userInfo,
    host: base.host,
    port: base.hasPort ? base.port : null,
    pathSegments: segments,
  );
}

/// Whether [candidate] is still the chat page itself.
///
/// Compared by PATH, not merely by origin, and the reason is specific. The
/// chat page carries a real "Powered by Telybot" link, and the widget builds it
/// from its own script origin:
///
///     a.href = apiBase.replace('/api/business/v1', '') + '/business/';
///
/// which on the default deployment is `https://telybot.com/` —
/// the SAME origin as `https://telybot.com/chat/{clientId}`. An origin
/// comparison therefore answers "yes, that is ours", the WebView navigates in
/// place, and the customer's conversation is replaced by a marketing site with
/// no route back. It does not recover: the widget re-greets on mount and
/// persists nothing but a session id, so every message on screen is gone.
///
/// A query or a #fragment on the chat page is still the chat page. Anything
/// else on that host is not.
bool staysInChat(Uri candidate, Uri chatUrl) {
  if (candidate.scheme.isEmpty || candidate.host.isEmpty) {
    return false;
  }
  if (candidate.scheme.toLowerCase() != chatUrl.scheme.toLowerCase() ||
      candidate.host.toLowerCase() != chatUrl.host.toLowerCase() ||
      candidate.port != chatUrl.port) {
    return false;
  }
  final String here = candidate.path;
  final String chat = chatUrl.path;
  return here == chat || here.startsWith('$chat/');
}

/// Whether a redirect of the first load, before the chat has rendered, may be
/// followed in place (CONTRACT.md rule 2): the chat page's own path, on the
/// configured host or its `www.` twin — always compared with the [configured]
/// one, never one [followed] since — never from https down to http, and on the
/// same port (a move from one scheme's standard port to the other's is the
/// same port).
bool followsFirstLoadRedirect(Uri target, {required Uri configured, Uri? followed}) {
  final String scheme = target.scheme.toLowerCase();
  if (scheme != 'https' && scheme != 'http') {
    return false;
  }
  if (scheme == 'http' && (configured.scheme == 'https' || followed?.scheme == 'https')) {
    return false;
  }
  final String host = target.host.toLowerCase();
  final String chat = configured.host.toLowerCase();
  if (host != chat && host != 'www.$chat' && 'www.$host' != chat) {
    return false;
  }
  if (_explicitPort(target) != _explicitPort(configured)) {
    return false;
  }
  return target.path == configured.path || target.path.startsWith('${configured.path}/');
}

/// The port when it is not the scheme's own; null for "the standard one".
int? _explicitPort(Uri url) {
  final int standard = url.scheme.toLowerCase() == 'http' ? 80 : 443;
  return url.hasPort && url.port != standard ? url.port : null;
}

/// Whether an HTTP error means the chat page itself did not load. [request] is
/// what failed, where the platform says (Android, which reports sub-resources
/// too); where it does not (iOS), only a load that has not shown the chat
/// ([loadRendered] false) is failed by it.
bool httpErrorIsTheChats(Uri? request, {required Uri chatUrl, required bool loadRendered, Uri? followed}) {
  if (request == null) {
    return !loadRendered;
  }
  return staysInChat(request, chatUrl) || (followed != null && staysInChat(request, followed));
}

/// Schemes the WebView uses to talk to itself rather than to open anything a
/// person could read.
///
/// `about:blank` in particular is loaded internally during teardown and on
/// some `target="_blank"` paths; handing it to a link handler would flash a
/// blank browser tab at the customer for no reason.
bool isInternalScheme(String scheme) {
  const Set<String> internal = <String>{'about', 'blob', 'data', 'javascript'};
  return internal.contains(scheme.toLowerCase());
}

/// A host on the developer's own network: localhost, `.local`, loopback,
/// private and link-local addresses — the only hosts a plain `http://`
/// baseUrl may name. The same rule in every Telybot SDK (CONTRACT.md).
bool isLocalHost(String host) {
  String h = host.toLowerCase();
  if (h.startsWith('[') && h.endsWith(']')) {
    h = h.substring(1, h.length - 1);
  }
  if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) {
    return true;
  }
  // No leading zeros: a WebView reads `010.1.1.1` as octal, the public 8.1.1.1.
  final RegExpMatch? v4 =
      RegExp(r'^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})$').firstMatch(h);
  if (v4 != null) {
    final int a = int.parse(v4.group(1)!);
    final int b = int.parse(v4.group(2)!);
    return a == 127 || a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) || (a == 169 && b == 254);
  }
  if (h.contains(':')) {
    return h == '::1' || RegExp(r'^f[cd][0-9a-f]{0,2}:').hasMatch(h) || RegExp(r'^fe[89ab][0-9a-f]?:').hasMatch(h);
  }
  return false;
}

/// The only schemes the chat ever hands to the system (CONTRACT.md rule 2).
///
/// An allowlist, so a scheme nobody vetted — another app's deep link, an
/// Android `intent:` — cannot arrive in an answer later and launch an app:
/// the chat's answers are partly written from content this SDK does not
/// control. `upi` is there because the chat does show payment links.
bool isExternalScheme(String scheme) {
  const Set<String> external = <String>{'http', 'https', 'mailto', 'tel', 'sms', 'whatsapp', 'upi', 'geo', 'maps'};
  return external.contains(scheme.toLowerCase());
}
