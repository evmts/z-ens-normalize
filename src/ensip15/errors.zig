//! ENSIP15 Error Types
//!
//! This file defines all possible errors that can occur during
//! ENS name normalization according to ENSIP15 specification.

/// The validation stage emits only these errors. Allocation and UTF-8
/// errors are propagated separately by the normalization pipeline.
pub const ValidationError = error{
    /// Empty label (consecutive dots or leading/trailing dot)
    EmptyLabel,

    /// Underscore appears after non-underscore character
    LeadingUnderscore,

    /// Characters 3-4 are both hyphens (like xn--)
    InvalidLabelExtension,

    /// Combining mark at start of label
    CMLeading,

    /// Combining mark after emoji
    CMAfterEmoji,

    /// Fenced character (e.g. U+2019) at start of label
    FencedLeading,

    /// Fenced character at end of label
    FencedTrailing,

    /// Fenced characters adjacent to each other
    FencedAdjacent,

    /// Codepoint not allowed in any group
    DisallowedCharacter,

    /// Whole confusable sequence detected
    WholeConfusable,

    /// Duplicate non-spacing marks in sequence
    NSMDuplicate,

    /// Excessive non-spacing marks (exceeds maximum)
    NSMExcessive,

    /// Illegal mixture of characters from incompatible groups
    IllegalMixture,
};

/// Retain the broader internal error vocabulary for callers of this module.
pub const Error = ValidationError || error{
    MixedGroups,
    InvalidCodepoint,
    InvalidEmoji,
    InvalidNormalization,
    InvalidGroup,
};
