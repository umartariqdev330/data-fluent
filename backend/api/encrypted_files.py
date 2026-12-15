"""Encrypted file storage for user data at rest (report files, uploaded spreadsheets).

Files are encrypted with the same Fernet key as saved database passwords and stored under a
directory from settings, with random names. Callers only ever handle the stored name.
"""

import secrets
from pathlib import Path

from django.conf import settings

from api.controllers.connections.security import decrypt_bytes, encrypt_bytes


class EncryptedFileStore:
    def __init__(self, directory_setting):
        self.directory_setting = directory_setting

    @property
    def directory(self):
        return Path(getattr(settings, self.directory_setting))

    def save(self, data):
        """Encrypt and store `data`; returns the stored file's name (not a path)."""
        self.directory.mkdir(parents=True, exist_ok=True)
        stored_name = f"{secrets.token_hex(16)}.enc"
        (self.directory / stored_name).write_bytes(encrypt_bytes(data))
        return stored_name

    def read(self, stored_name):
        """Decrypted contents, or None when the file is gone."""
        path = self._path(stored_name)
        if path is None or not path.is_file():
            return None
        return decrypt_bytes(path.read_bytes())

    def delete(self, stored_name):
        path = self._path(stored_name)
        if path is not None:
            path.unlink(missing_ok=True)

    def _path(self, stored_name):
        """Resolve a stored name inside the directory only (never an arbitrary path)."""
        name = Path(stored_name or "").name
        if not name.endswith(".enc"):
            return None
        return self.directory / name


reports = EncryptedFileStore("REPORTS_DIR")
uploads = EncryptedFileStore("UPLOADS_DIR")
