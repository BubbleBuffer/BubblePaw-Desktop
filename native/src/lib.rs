//! BubblePaw Desktop's native side: a thin handle over `bubblepaw-sdk`.
//!
//! It carries host-API JSON-RPC and nothing else. Which methods exist and what
//! they mean is Core's business; the Dart side owns the protocol parsing.

pub mod api;
mod frb_generated;
#[cfg(feature = "local-host")]
mod host_setup;
#[cfg(all(test, not(feature = "local-host")))]
mod remote_only_tests;
#[cfg(all(test, feature = "local-host"))]
mod remote_tests;
mod share;
#[cfg(all(test, feature = "local-host"))]
mod sharing_tests;

/// The Core build this build embeds: the short `rev` of `bubblepaw-sdk` in Cargo.toml
/// until Core has a release, then the release version and its `tag`.
pub const CORE_VERSION: &str = "c213c41";

#[cfg(test)]
mod tests {
    #[test]
    fn core_version_matches_the_pinned_rev() {
        let manifest = include_str!("../Cargo.toml");
        assert!(
            manifest.contains(&format!("rev = \"{}", super::CORE_VERSION)),
            "CORE_VERSION and the bubblepaw-sdk rev in Cargo.toml disagree"
        );
    }
}
