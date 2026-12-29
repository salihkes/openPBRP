"""Signs a server's manifest.json so the client can trust the list of content it downloads."""

import base64
import sys
from pathlib import Path

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

ROOT = Path(__file__).resolve().parents[2]
KEY_BITS = 3072
PUBLIC_EXPONENT = 65537
PRIVATE_KEY = Path("server/config/manifest_key.pem")
PUBLIC_KEY = Path("client/data/manifest.pub")
MANIFEST = Path("server/assets/manifest.json")
SIGNATURE = Path("server/assets/manifest.sig")


def _private_key(path):
    """The signing key, made on first use and readable only by its owner."""
    if path.exists():
        return serialization.load_pem_private_key(path.read_bytes(), password=None)
    key = rsa.generate_private_key(public_exponent=PUBLIC_EXPONENT, key_size=KEY_BITS)
    pem = key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.touch(mode=0o600)
    path.write_bytes(pem)
    print(f"new signing key: {path}")
    return key


def _write_public_key(key, path):
    pem = key.public_key().public_bytes(
        serialization.Encoding.PEM,
        serialization.PublicFormat.SubjectPublicKeyInfo,
    )
    if path.exists() and path.read_bytes() == pem:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(pem)
    print(f"public key: {path}")


def sign(root, assets=None):
    """Signs the manifest in `assets`, or the main server's; False when there is none to sign."""
    key = _private_key(root / PRIVATE_KEY)
    _write_public_key(key, root / PUBLIC_KEY)
    manifest = assets / MANIFEST.name if assets else root / MANIFEST
    if not manifest.exists():
        print(f"no manifest at {manifest}; build the packs first")
        return False
    signature = key.sign(manifest.read_bytes(), padding.PKCS1v15(), hashes.SHA256())
    signed = manifest.with_name(SIGNATURE.name)
    signed.write_bytes(base64.b64encode(signature) + b"\n")
    print(f"signed: {signed}")
    return True


if __name__ == "__main__":
    sys.exit(0 if sign(ROOT) else 1)
