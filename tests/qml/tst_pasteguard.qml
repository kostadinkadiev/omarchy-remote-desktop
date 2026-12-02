import QtQuick
import QtTest
import "../../lib/Model.js" as Model

// Mirrors Panel.qml's GuardedField on a plain TextInput, which is what TextField is
// built on, so the Qt behaviour it relies on is checked wherever Qt runs. Editing
// goes through the same Model.js functions; test_contract.py pins both copies of the
// handler to the same statements.
Item {
    id: page
    width: 400
    height: 200
    // Keys the guarded field must let through, as Panel.qml relies on them.
    property int escapes: 0
    property int returns: 0
    Keys.onEscapePressed: escapes++
    Keys.onReturnPressed: returns++

    TextInput {
        id: control
        width: 200
        height: 30
    }

    TextInput {
        id: guarded
        y: 60
        width: 200
        height: 30
        property bool active: true
        property bool pasteAllowed: true
        property var accepts: null
        property int requests: 0
        property int swallowed: 0
        readOnly: true
        activeFocusOnTab: true
        Rectangle {
            objectName: "caret"
            x: guarded.cursorRectangle.x
            y: guarded.cursorRectangle.y
            width: 2
            height: guarded.cursorRectangle.height
            color: "white"
            visible: guarded.active && guarded.activeFocus
        }

        function adopt(result) {
            if (!result) return
            guarded.text = result.text
            guarded.cursorPosition = result.cursor
        }
        function replaceSelection(fragment) {
            guarded.adopt(Model.replaceRange(guarded.text, guarded.selectionStart, guarded.selectionEnd,
                                             fragment, guarded.maximumLength, guarded.accepts))
        }
        function eraseSelection(forward) {
            guarded.adopt(Model.eraseRange(guarded.text, guarded.selectionStart, guarded.selectionEnd, forward))
        }

        Keys.onPressed: function(event) {
            if (event.matches(StandardKey.Paste)) {
                event.accepted = true
                if (guarded.pasteAllowed && guarded.active) guarded.requests++
            } else if (event.key === Qt.Key_Menu) {
                event.accepted = true
            } else if (!guarded.active) {
                return
            } else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
                event.accepted = true
                guarded.eraseSelection(event.key === Qt.Key_Delete)
            } else if (event.matches(StandardKey.Cut)) {
                event.accepted = true
                if (guarded.echoMode === TextInput.Normal && guarded.selectedText.length) {
                    guarded.copy()
                    guarded.eraseSelection(false)
                }
            } else if (Model.isTyped(event.text) && !(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier))) {
                event.accepted = true
                guarded.replaceSelection(event.text)
            }
        }
        MouseArea {
            anchors.fill: parent
            z: 2
            acceptedButtons: Qt.MiddleButton | Qt.RightButton
            onPressed: function(mouse) { mouse.accepted = true; guarded.swallowed++ }
        }
    }

    TextInput {
        id: following
        y: 120
        width: 200
        height: 30
        activeFocusOnTab: true
    }

    TestCase {
        name: "PasteGuard"
        when: windowShown

        function init() {
            guarded.active = true
            guarded.pasteAllowed = true
            guarded.accepts = null
            guarded.maximumLength = 32767
            guarded.echoMode = TextInput.Normal
            guarded.text = ""
            guarded.requests = 0
            guarded.swallowed = 0
            page.escapes = 0
            page.returns = 0
            guarded.forceActiveFocus()
        }

        function seedClipboard(text) {
            control.text = text
            control.selectAll()
            control.copy()
            control.text = ""
            control.forceActiveFocus()
            keySequence(StandardKey.Paste)
            if (control.text !== text) skip("No usable clipboard on this platform")
            guarded.forceActiveFocus()
        }

        function type(text) {
            for (var i = 0; i < text.length; i++) keyClick(text.charAt(i))
        }

        function caret() {
            for (var i = 0; i < guarded.children.length; i++)
                if (guarded.children[i].objectName === "caret") return guarded.children[i]
            return null
        }

        function test_caret_shows_only_while_typing_is_possible() {
            // Qt paints no caret in a read-only input; the field draws its own.
            verify(caret() !== null)
            verify(caret().visible)
            // It follows the cursor, which Qt still moves in a read-only input.
            type("abc")
            compare(caret().x, guarded.cursorRectangle.x)
            var end = caret().x
            keyClick(Qt.Key_Home)
            verify(caret().x < end)
            guarded.active = false
            verify(!caret().visible)
            guarded.active = true
            following.forceActiveFocus()
            verify(!caret().visible)
        }

        function test_field_is_never_writable_to_qt() {
            verify(guarded.readOnly)
            guarded.active = false
            verify(guarded.readOnly)
        }

        function test_qt_does_not_evaluate_paste_for_the_field() {
            // The read-only gate is what keeps Qt from fetching the payload; a
            // writable control with the same clipboard reports that it could paste.
            seedClipboard("from-clipboard")
            control.forceActiveFocus()
            verify(control.canPaste)
            verify(!guarded.canPaste)
        }

        function test_typing_edits_at_the_cursor() {
            type("abc")
            compare(guarded.text, "abc")
            keyClick(Qt.Key_Left)
            keyClick(Qt.Key_Left)
            type("X")
            compare(guarded.text, "aXbc")
            keyClick(Qt.Key_End)
            type("d")
            compare(guarded.text, "aXbcd")
        }

        function test_backspace_delete_and_selection() {
            type("abcd")
            keyClick(Qt.Key_Backspace)
            compare(guarded.text, "abc")
            keyClick(Qt.Key_Home)
            keyClick(Qt.Key_Delete)
            compare(guarded.text, "bc")
            guarded.selectAll()
            type("z")
            compare(guarded.text, "z")
        }

        function test_limits_and_accepted_characters() {
            guarded.maximumLength = 5
            guarded.accepts = /[0-9]/
            type("33a8x9123")
            compare(guarded.text, "33891")
        }

        function test_navigation_keys_reach_qt_and_the_panel() {
            // Tab, Enter and Escape carry control characters as event text; typing
            // must not swallow them, or the panel could not be left or submitted.
            type("ab")
            keyClick(Qt.Key_Escape)
            keyClick(Qt.Key_Return)
            compare(page.escapes, 1)
            compare(page.returns, 1)
            compare(guarded.text, "ab")
            keyClick(Qt.Key_Tab)
            verify(following.activeFocus)
            compare(guarded.text, "ab")
        }

        function test_chords_are_not_typed() {
            type("ab")
            keyClick(Qt.Key_B, Qt.ControlModifier)
            keyClick(Qt.Key_Z, Qt.ControlModifier)
            compare(guarded.text, "ab")
        }

        function test_inactive_field_takes_no_typing() {
            guarded.active = false
            type("abc")
            keyClick(Qt.Key_Backspace)
            compare(guarded.text, "")
        }

        function test_native_paste_shortcuts_are_refused_and_a_bounded_paste_requested() {
            seedClipboard("from-clipboard")
            keySequence(StandardKey.Paste)
            compare(guarded.text, "")
            compare(guarded.requests, 1)
            keyClick(Qt.Key_Insert, Qt.ShiftModifier)
            compare(guarded.text, "")
            keyClick(Qt.Key_Menu)
            compare(guarded.text, "")
        }

        function test_field_that_disallows_paste_requests_nothing() {
            seedClipboard("from-clipboard")
            guarded.pasteAllowed = false
            keySequence(StandardKey.Paste)
            compare(guarded.text, "")
            compare(guarded.requests, 0)
        }

        function test_inactive_field_requests_nothing() {
            guarded.active = false
            keySequence(StandardKey.Paste)
            compare(guarded.requests, 0)
        }

        function test_middle_and_right_buttons_never_reach_the_input() {
            seedClipboard("from-clipboard")
            mouseClick(guarded, 20, 10, Qt.MiddleButton)
            mouseClick(guarded, 20, 10, Qt.RightButton)
            compare(guarded.swallowed, 2)
            compare(guarded.text, "")
        }
    }
}
