//! Errors returned by Quicktok operations.

pub const Error = error{
    TokenizerInitFailed,
    TokenizerClosed,
    InputTooLarge,
    TokenizationFailed,
};
