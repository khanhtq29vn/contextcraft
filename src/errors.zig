//! Errors returned by ContextCraft operations.

pub const Error = @import("quicktok").Error || @import("analysis/Analysis.zig").Error || @import("secrets.zig").Error || error{
    InvalidSpan,
    InvalidTokenBudget,
    InvalidFileSizeLimit,
    InvalidXmlCharacter,
    UnavailableTier,
    BudgetTooSmall,
};
