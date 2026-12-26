"""A file's stamp: what changes whenever the file is written again."""


def file_stamp(path):
    """The file's modification time and size, or None when it cannot be read."""
    try:
        stat = path.stat()
    except OSError:
        return None
    return (stat.st_mtime_ns, stat.st_size)
