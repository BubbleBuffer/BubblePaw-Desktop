//! The device key as the contents of a key file to hand to a save dialog. The
//! same file Core's `export_device_key` writes; Core only writes to a path,
//! which a phone's save dialog does not have.

use std::path::Path;

use anyhow::{bail, Context, Result};
use bubblepaw_remote::device::KeyFile;
use zeroize::Zeroizing;

/// The key in `key_file` as a key file protected by `passphrase`. Nothing is
/// written to disk and the plain key does not leave this function.
pub(crate) fn protected_key_file(key_file: &Path, passphrase: &str) -> Result<Vec<u8>> {
    if passphrase.is_empty() {
        bail!("a passphrase is required to export the device key");
    }
    let text = Zeroizing::new(
        std::fs::read_to_string(key_file).context("there is no device key to export yet")?,
    );
    let plain = KeyFile::parse(&text).context("the device key file is not valid")?;
    if plain.is_protected() {
        bail!("the device key is passphrase-protected; BubblePaw keeps a plain one");
    }
    let protected = plain
        .rewrap(None, Some(passphrase))
        .context("could not protect the key file")?;
    Ok(protected
        .to_json()
        .context("could not encode the key file")?
        .into_bytes())
}
