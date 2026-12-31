package com.svaram.app.accessibility

import android.os.Build
import android.os.Bundle
import android.view.accessibility.AccessibilityNodeInfo

enum class InsertionOutcome(val wireValue: String) {
    COPIED("COPIED"),
    COPY_FAILED("COPY_FAILED"),
    REVIEW_LANGUAGE("REVIEW_LANGUAGE"),
    INSERTED("INSERTED"),
    RESTRICTED_FIELD("RESTRICTED_FIELD"),
    TARGET_LOST("TARGET_LOST"),
    INSERTION_UNSUPPORTED("INSERTION_UNSUPPORTED"),
    EMPTY_TEXT("EMPTY_TEXT"),
}

data class TextInsertionComputation(
    val updatedText: String,
    val cursorIndex: Int,
)

/**
 * Inserts dictated text directly into a focused AccessibilityNodeInfo at the
 * active cursor/selection range via ACTION_SET_TEXT + ACTION_SET_SELECTION,
 * without touching the clipboard.
 */
object AccessibilityTextInserter {

    private val NO_LEADING_SPACE_CHARS = setOf(
        '.', ',', '!', '?', ':', ';', ')', ']', '}', '…', '%',
    )

    private val NO_TRAILING_SPACE_OPENERS = setOf(
        '(', '[', '{', '"', '\'', '“', '‘', '\n', '\t',
    )

    /**
     * Pure JVM text-splice computation tested independently of Android framework classes.
     */
    fun computeTextInsertion(
        existingText: String?,
        isShowingHintText: Boolean,
        selectionStart: Int,
        selectionEnd: Int,
        dictatedText: String,
        maxTextLength: Int = -1,
    ): TextInsertionComputation {
        val cleaned = dictatedText.trim()
        val current = if (isShowingHintText || existingText == null) "" else existingText

        if (cleaned.isEmpty()) {
            val end = current.length
            return TextInsertionComputation(updatedText = current, cursorIndex = end)
        }

        val hasSelection = selectionStart >= 0 && selectionEnd >= 0
        val start = if (hasSelection) {
            minOf(selectionStart, selectionEnd).coerceIn(0, current.length)
        } else {
            current.length
        }
        val end = if (hasSelection) {
            maxOf(selectionStart, selectionEnd).coerceIn(0, current.length)
        } else {
            current.length
        }

        val before = current.substring(0, start)
        val after = current.substring(end)

        val prefixSpace = if (before.isNotEmpty() &&
            !before.last().isWhitespace() &&
            before.last() !in NO_TRAILING_SPACE_OPENERS &&
            cleaned.first() !in NO_LEADING_SPACE_CHARS
        ) {
            " "
        } else {
            ""
        }

        val suffixSpace = if (after.isNotEmpty() &&
            !after.first().isWhitespace() &&
            after.first() !in NO_LEADING_SPACE_CHARS &&
            !cleaned.last().isWhitespace()
        ) {
            " "
        } else {
            ""
        }

        val fullText = StringBuilder(before.length + cleaned.length + after.length + 2)
            .append(before)
            .append(prefixSpace)
            .append(cleaned)
            .append(suffixSpace)
            .append(after)
            .toString()

        val rawCursor = before.length + prefixSpace.length + cleaned.length

        return if (maxTextLength > 0 && fullText.length > maxTextLength) {
            TextInsertionComputation(
                updatedText = fullText.take(maxTextLength),
                cursorIndex = rawCursor.coerceAtMost(maxTextLength),
            )
        } else {
            TextInsertionComputation(
                updatedText = fullText,
                cursorIndex = rawCursor,
            )
        }
    }

    fun insertIntoNode(
        node: AccessibilityNodeInfo?,
        expectedSession: InputTargetMetadata?,
        ownPackageName: String,
        dictatedText: String,
    ): InsertionOutcome {
        val cleaned = dictatedText.trim()
        if (cleaned.isEmpty()) return InsertionOutcome.EMPTY_TEXT
        if (node == null) return InsertionOutcome.TARGET_LOST

        val refreshed = try {
            node.refresh()
        } catch (_: Exception) {
            false
        }
        if (!refreshed) return InsertionOutcome.TARGET_LOST

        val (eligibility, liveMeta) = InputTargetInspector.inspectNode(node, ownPackageName)
        if (eligibility == TargetEligibilityReason.PASSWORD_OR_PIN) {
            return InsertionOutcome.RESTRICTED_FIELD
        }
        if (eligibility != TargetEligibilityReason.ELIGIBLE || liveMeta == null) {
            return if (eligibility == TargetEligibilityReason.NOT_EDITABLE ||
                eligibility == TargetEligibilityReason.NOT_ENABLED
            ) {
                InsertionOutcome.RESTRICTED_FIELD
            } else {
                InsertionOutcome.TARGET_LOST
            }
        }

        // Prevent silently inserting into a different app or stale window after focus changed.
        if (expectedSession != null) {
            if (liveMeta.packageName != expectedSession.packageName) {
                return InsertionOutcome.TARGET_LOST
            }
            if (expectedSession.windowId > 0 &&
                liveMeta.windowId > 0 &&
                liveMeta.windowId != expectedSession.windowId
            ) {
                return InsertionOutcome.TARGET_LOST
            }
        }

        val isHint = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            node.isShowingHintText
        } else {
            false
        }

        val existingText = node.text?.toString()
        val selStart = node.textSelectionStart
        val selEnd = node.textSelectionEnd

        val computation = computeTextInsertion(
            existingText = existingText,
            isShowingHintText = isHint,
            selectionStart = selStart,
            selectionEnd = selEnd,
            dictatedText = cleaned,
            maxTextLength = liveMeta.maxTextLength,
        )

        val setTextArgs = Bundle().apply {
            putCharSequence(
                AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
                computation.updatedText,
            )
        }
        val textApplied = try {
            node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, setTextArgs)
        } catch (_: Exception) {
            false
        }

        if (!textApplied) {
            return InsertionOutcome.INSERTION_UNSUPPORTED
        }

        val selectionArgs = Bundle().apply {
            putInt(
                AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT,
                computation.cursorIndex,
            )
            putInt(
                AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT,
                computation.cursorIndex,
            )
        }
        try {
            node.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, selectionArgs)
        } catch (_: Exception) {
            // Selection update failure does not negate successful text insertion.
        }

        return InsertionOutcome.INSERTED
    }
}
