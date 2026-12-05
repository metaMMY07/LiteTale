"""Check the actual DEX class definitions, not reflection-name string matches."""
import struct
import zipfile


def defined_classes(data):
    if len(data) < 112 or data[:4] != b'dex\n':
        raise ValueError('Not a standard DEX file')
    string_count, strings = struct.unpack_from('<II', data, 56)
    type_count, types = struct.unpack_from('<II', data, 64)
    class_count, classes = struct.unpack_from('<II', data, 96)
    for i in range(class_count):
        type_index = struct.unpack_from('<I', data, classes + i * 32)[0]
        if type_index >= type_count:
            raise ValueError('Invalid DEX class type')
        string_index = struct.unpack_from('<I', data, types + type_index * 4)[0]
        if string_index >= string_count:
            raise ValueError('Invalid DEX class descriptor')
        offset = struct.unpack_from('<I', data, strings + string_index * 4)[0]
        # Skip the ULEB128 UTF-16 length; class descriptors themselves are ASCII.
        for _ in range(5):
            byte = data[offset]
            offset += 1
            if byte < 128:
                break
        else:
            raise ValueError('Invalid DEX string length')
        yield data[offset:data.index(0, offset)].decode('utf-8', errors='replace')


def verify_plugin_registration(apk):
    registrant = 'Lio/flutter/plugins/GeneratedPluginRegistrant;'
    with zipfile.ZipFile(apk) as archive:
        dex_files = [n for n in archive.namelist()
                     if n.startswith('classes') and n.endswith('.dex') and '/' not in n]
        if not any(registrant in set(defined_classes(archive.read(n))) for n in dex_files):
            raise AssertionError(
                'APK is missing the GeneratedPluginRegistrant class definition; '
                'native plugins cannot initialize. Regenerate with flutter pub get and rebuild.'
            )
    return True
