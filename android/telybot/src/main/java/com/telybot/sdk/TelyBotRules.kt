package com.telybot.sdk

import org.json.JSONObject
import java.security.MessageDigest

/**
 * The decisions the chat makes about URLs, files and crashes, with no Android type in them, so
 * that they can be tested off a device.
 */
internal object TelyBotRules {

    /** The page takes up to 500 characters; anything longer is cut, not refused. */
    private const val QUESTION_MAX = 500

    /** A renderer that dies again this soon is not reloaded by itself. */
    private const val CRASH_WINDOW_MS = 60_000L

    const val MSG_NO_FILE_PICKER = "No app on this phone can pick a file."

    /** Trimmed, at most 500 whole characters (never half an emoji); null when nothing is left. */
    fun question(text: String?): String? {
        val t = text?.trim().orEmpty()
        if (t.isEmpty()) return null
        if (t.codePointCount(0, t.length) <= QUESTION_MAX) return t
        return t.substring(0, t.offsetByCodePoints(0, QUESTION_MAX))
    }

    /**
     * The URL of the [n]th load after the first (CONTRACT.md, 2.1.1). With a user token it still
     * says who is signed in, or the page reads the load as a sign-out. The query is what makes it
     * a load: the same URL plus a #fragment is a same-document jump. [token] is already a JWT
     * ([TelyBotUser.of]), so it needs no encoding.
     */
    fun laterLoadUrl(chatUrl: String, token: String?, n: Int): String =
        if (token.isNullOrEmpty()) chatUrl else "$chatUrl?again=$n#user=$token"

    /**
     * True only for the chat page itself: the exact scheme + host + port it is served from, AND
     * its own path. The origin alone is not enough: the "Powered by Telybot" link CONTRACT rule 2
     * is written about points at the marketing site on the SAME host the chat is served from, and
     * an origin-only test would keep it in the WebView and replace the conversation. A query or a
     * #fragment on the chat page is still the chat page.
     */
    fun isChatPage(
        scheme: String?, host: String?, port: Int, path: String?,
        pageScheme: String?, pageHost: String?, pagePort: Int, pagePath: String?
    ): Boolean {
        if (!scheme.equals(pageScheme, ignoreCase = true)) return false
        if (!host.equals(pageHost, ignoreCase = true)) return false
        if (effectivePort(scheme, port) != effectivePort(pageScheme, pagePort)) return false
        val here = path.orEmpty()
        val chat = pagePath.orEmpty()
        return here == chat || here.startsWith("$chat/")
    }

    private fun effectivePort(scheme: String?, port: Int): Int {
        if (port != -1) return port
        return if (scheme.equals("http", ignoreCase = true)) 80 else 443
    }

    /**
     * Where a first-load redirect may go: the configured chat host or its www. form, either way
     * round, over http(s) — and never from https down to http.
     */
    fun isSameSite(scheme: String?, host: String?, chatHost: String?, pageScheme: String?): Boolean {
        val s = scheme?.lowercase()
        if (s != "https" && !(s == "http" && pageScheme.equals("http", ignoreCase = true))) return false
        val to = host?.lowercase() ?: return false
        val home = chatHost?.lowercase() ?: return false
        return to == home || to == "www.$home" || "www.$to" == home
    }

    /**
     * The rest of the first-load redirect rule, the same on every platform: the chat page's own
     * path, and the same port (a move from one scheme's standard port to the other's is the same
     * port). A redirect elsewhere on the host is not the chat page.
     */
    fun isSameChatPage(
        scheme: String?, port: Int, path: String?,
        chatScheme: String?, chatPort: Int, chatPath: String?
    ): Boolean {
        if (explicitPort(scheme, port) != explicitPort(chatScheme, chatPort)) return false
        val here = path.orEmpty()
        val chat = chatPath.orEmpty()
        return here == chat || here.startsWith("$chat/")
    }

    /** The port when it is not the scheme's own; null for "the standard one". */
    private fun explicitPort(scheme: String?, port: Int): Int? =
        if (port == -1 || port == (if (scheme.equals("http", ignoreCase = true)) 80 else 443)) null else port

    /** `data:`, `blob:` and `javascript:` are the page talking to itself: blocked silently. */
    fun isSilentlyBlocked(scheme: String?): Boolean =
        scheme?.lowercase() in setOf("data", "blob", "javascript")

    /** A jump within the document that is already up: only the #fragment differs. */
    fun isFragmentJump(target: String, current: String?): Boolean =
        '#' in target && target.substringBefore('#') == current?.substringBefore('#')

    /**
     * Whether a dead renderer is reloaded without asking: yes, unless one already died within the
     * last minute. [lastDeath] and [now] are on the same clock; null for no earlier death.
     */
    fun mayReloadAfterCrash(lastDeath: Long?, now: Long): Boolean =
        lastDeath == null || now - lastDeath >= CRASH_WINDOW_MS

    /**
     * The MIME types of an `<input accept>` list: types are kept, `.ext` entries are looked up,
     * anything unknown is dropped. Empty means "anything".
     */
    fun fileTypes(accept: List<String>, typeOfExtension: (String) -> String?): List<String> =
        accept.flatMap { it.split(',') }.mapNotNull { entry ->
            val e = entry.trim().lowercase()
            when {
                e.startsWith(".") -> typeOfExtension(e.substring(1)) ?: FALLBACK_TYPES[e]
                '/' in e -> e
                else -> null
            }
        }.distinct()

    // ------------------------------------------------------------------------ whose replies

    /**
     * Who a [TelyBot.setUser] token says the customer is: its payload's `sub`, a string or a
     * number, read WITHOUT verifying it (the server does that). Null for anything else: the
     * customer is unknown.
     */
    fun subject(token: String): String? {
        val parts = token.split('.')
        if (parts.size != 3) return null
        val payload = base64Url(parts[1]) ?: return null
        val sub = try {
            JSONObject(String(payload, Charsets.UTF_8)).opt("sub")
        } catch (notJson: Exception) {
            return null
        }
        return when (sub) {
            is String -> sub.ifEmpty { null }
            is Number -> sub.toString()
            else -> null
        }
    }

    /** Unpadded base64url; written out, as java.util.Base64 needs Android 8. */
    private fun base64Url(text: String): ByteArray? {
        if (text.length % 4 == 1) return null
        val out = ByteArray(text.length * 3 / 4)
        var bits = 0
        var held = 0
        var n = 0
        for (c in text) {
            val v = when (c) {
                in 'A'..'Z' -> c - 'A'
                in 'a'..'z' -> c - 'a' + 26
                in '0'..'9' -> c - '0' + 52
                '-' -> 62
                '_' -> 63
                else -> return null
            }
            bits = (bits shl 6) or v
            held += 6
            if (held >= 8) {
                held -= 8
                out[n++] = (bits shr held).toByte()
            }
        }
        return out
    }

    /**
     * The short, one-way mark of whose the waiting replies are: it is what is kept in memory and
     * on disk, never the id or the token. An unknown customer is the token itself, so only the
     * very same token is the same customer. Null for no token.
     */
    fun ownerMark(token: String?): String? {
        if (token.isNullOrEmpty()) return null
        val identity = subject(token)?.let { "sub:$it" } ?: "token:$token"
        val digest = MessageDigest.getInstance("SHA-256").digest(identity.toByteArray(Charsets.UTF_8))
        return digest.take(8).joinToString("") { "%02x".format(java.util.Locale.ROOT, it.toInt() and 0xff) }
    }

    /**
     * Whether the waiting replies and the unread mark go. [stored]: the mark kept beside the
     * waits; [previous] and [next]: the marks of the token replaced and the new one;
     * [signedOut]: [TelyBot.clearUser] was called.
     */
    fun forgetsWaits(stored: String?, previous: String?, next: String?, signedOut: Boolean): Boolean =
        signedOut || (previous != null && previous != next) || (stored != null && stored != next)

    /** Extensions the hosted page offers that older Androids have no type for. */
    private val FALLBACK_TYPES = mapOf(".md" to "text/markdown", ".csv" to "text/csv")
}
