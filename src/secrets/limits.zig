//! Bounded detection resources, shared by serial and parallel scans.

pub const max_findings = 100_000;
pub const dfa_states = 256;
pub const step_budget = 100_000_000;
