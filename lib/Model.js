// Used by QML and tested in Qt's JavaScript engine.
function localPath(url) {
    return decodeURIComponent(String(url).replace(/^file:\/\//, ""))
}

function decode(text) {
    if (typeof text !== "string" || text.length > 65536)
        return { ok: false, error: "The helper returned too much data." }
    try {
        var value = JSON.parse(text)
        if (!value || typeof value !== "object" || Array.isArray(value) || typeof value.ok !== "boolean")
            throw new Error("Invalid response")
        return value
    } catch (_) {
        return { ok: false, error: "Could not read the helper response. Try refreshing." }
    }
}

function active(state) {
    return ["Starting", "Ready", "Connected"].indexOf(state) !== -1
}

function label(address) {
    // Also safe for Qt controls whose internal Text is owned by Qt.
    return String(address || "").replace(/[<>&]/g, "").slice(0, 160)
}

// Editing for text fields that are never writable to Qt. Qt reads the whole
// clipboard payload on every clipboard change for any writable text input, so
// GuardedField stays read-only and applies keystrokes through these instead.
// Both return { text, cursor } for the field to adopt, or null to change nothing.

// Whether a key event's text is something to type. Tab, Enter, Escape and the
// like carry control characters as text and must reach Qt and the panel instead.
function isTyped(text) {
    text = String(text)
    for (var i = 0; i < text.length; i++) {
        var code = text.charCodeAt(i)
        if (code >= 32 && code !== 127) return true
    }
    return false
}

function isHighSurrogate(code) { return code >= 0xD800 && code <= 0xDBFF }
function isLowSurrogate(code) { return code >= 0xDC00 && code <= 0xDFFF }

// Replace [start, end) with the fragment, as typing or pasting would: control
// characters are dropped, characters the field does not accept are dropped, and
// the result never exceeds maximumLength. A pair split by the limit is dropped
// whole rather than leaving half a character behind.
function replaceRange(value, start, end, fragment, maximumLength, accepts) {
    value = String(value)
    fragment = String(fragment)
    var kept = ""
    for (var i = 0; i < fragment.length; i++) {
        var ch = fragment.charAt(i)
        var code = fragment.charCodeAt(i)
        if (code < 32 || code === 127) continue
        if (accepts && !accepts.test(ch)) continue
        kept += ch
    }
    var room = Math.max(0, maximumLength - (value.length - (end - start)))
    if (kept.length > room) {
        kept = kept.slice(0, room)
        if (kept.length && isHighSurrogate(kept.charCodeAt(kept.length - 1)))
            kept = kept.slice(0, -1)
    }
    if (!kept.length && start === end) return null
    return { text: value.slice(0, start) + kept + value.slice(end), cursor: start + kept.length }
}

// Delete the selection, or one character before (Backspace) or after (Delete)
// the cursor. A surrogate pair is removed together.
function eraseRange(value, start, end, forward) {
    value = String(value)
    if (start === end) {
        if (forward) {
            if (end >= value.length) return null
            end += isHighSurrogate(value.charCodeAt(end)) && isLowSurrogate(value.charCodeAt(end + 1)) ? 2 : 1
        } else {
            if (start <= 0) return null
            start -= isLowSurrogate(value.charCodeAt(start - 1)) && isHighSurrogate(value.charCodeAt(start - 2)) ? 2 : 1
        }
    }
    return { text: value.slice(0, start) + value.slice(end), cursor: start }
}
