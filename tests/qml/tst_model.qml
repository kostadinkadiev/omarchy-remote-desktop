import QtQuick
import QtTest
import "../../lib/Model.js" as Model

TestCase {
    name: "RemoteDesktopModel"
    function test_response_limits() {
        verify(!Model.decode("x".repeat(65537)).ok)
        verify(!Model.decode("not json").ok)
        verify(!Model.decode("[]").ok)
        verify(!Model.decode('{"ok":"yes"}').ok)
        verify(Model.decode('{"ok":true,"state":"Off"}').ok)
    }
    function test_text_boundaries() {
        compare(Model.label('<img src="https://example.invalid">&'), 'img src="https://example.invalid"')
        compare(Model.label("x".repeat(1000)).length, 160)
        compare(Model.localPath("file:///tmp/remote%20desktop/bin/helper"), "/tmp/remote desktop/bin/helper")
    }
    function test_observed_states() {
        verify(Model.active("Ready"))
        verify(Model.active("Connected"))
        verify(Model.active("Starting"))
        verify(!Model.active("Error"))
        verify(!Model.active("Off"))
    }

    function test_typing_replaces_the_range_within_limits() {
        compare(Model.replaceRange("ab", 2, 2, "c", 64, null), { text: "abc", cursor: 3 })
        compare(Model.replaceRange("ac", 1, 1, "b", 64, null), { text: "abc", cursor: 2 })
        compare(Model.replaceRange("abcd", 1, 3, "X", 64, null), { text: "aXd", cursor: 2 })
        compare(Model.replaceRange("abc", 3, 3, "defg", 5, null), { text: "abcde", cursor: 5 })
        compare(Model.replaceRange("full", 4, 4, "x", 4, null), null)
    }

    function test_typing_drops_control_and_unaccepted_characters() {
        compare(Model.replaceRange("a", 1, 1, "b\nc\u007f\u0000", 64, null), { text: "abc", cursor: 3 })
        compare(Model.replaceRange("33", 2, 2, "8x9", 5, /[0-9]/), { text: "3389", cursor: 4 })
        compare(Model.replaceRange("33", 2, 2, "x", 5, /[0-9]/), null)
        // Replacing a selection with nothing accepted still deletes the selection.
        compare(Model.replaceRange("3389", 0, 4, "x", 5, /[0-9]/), { text: "", cursor: 0 })
    }

    function test_limit_never_splits_a_surrogate_pair() {
        compare(Model.replaceRange("ab", 2, 2, "c\uD83D\uDE00", 4, null), { text: "abc", cursor: 3 })
        compare(Model.replaceRange("ab", 2, 2, "\uD83D\uDE00", 4, null), { text: "ab\uD83D\uDE00", cursor: 4 })
    }

    function test_erasing() {
        compare(Model.eraseRange("abc", 3, 3, false), { text: "ab", cursor: 2 })
        compare(Model.eraseRange("abc", 0, 0, false), null)
        compare(Model.eraseRange("abc", 1, 1, true), { text: "ac", cursor: 1 })
        compare(Model.eraseRange("abc", 3, 3, true), null)
        compare(Model.eraseRange("abcd", 1, 3, false), { text: "ad", cursor: 1 })
        compare(Model.eraseRange("a\uD83D\uDE00", 3, 3, false), { text: "a", cursor: 1 })
        compare(Model.eraseRange("\uD83D\uDE00b", 0, 0, true), { text: "b", cursor: 0 })
    }

    function test_only_printable_text_counts_as_typing() {
        verify(Model.isTyped("a"))
        verify(Model.isTyped("\u00e9"))
        verify(Model.isTyped("\uD83D\uDE00"))
        verify(!Model.isTyped(""))
        verify(!Model.isTyped("\t"))
        verify(!Model.isTyped("\r"))
        verify(!Model.isTyped("\u001b"))
        verify(!Model.isTyped("\u007f"))
    }
}
