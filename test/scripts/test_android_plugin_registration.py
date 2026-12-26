"""Regression fixtures for APK plugin registration; generated archives are not installable."""
import importlib.util
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZIP_DEFLATED, ZipFile

REGISTRANT = b"Lio/flutter/plugins/GeneratedPluginRegistrant;"
DECOY = b"Lio/flutter/plugins/OtherClass;"


def dex(*definitions):
    strings = (REGISTRANT, DECOY)
    strings_at = 112
    types_at = strings_at + 4 * len(strings)
    classes_at = types_at + 4 * len(strings)
    size = classes_at + 32 * len(definitions)
    data = bytearray(size)
    data[:8] = b"dex\n035\x00"
    struct.pack_into("<II", data, 56, len(strings), strings_at)
    struct.pack_into("<II", data, 64, len(strings), types_at)
    struct.pack_into("<II", data, 96, len(definitions), classes_at)
    for index, descriptor in enumerate(strings):
        struct.pack_into("<I", data, strings_at + 4 * index, len(data))
        struct.pack_into("<I", data, types_at + 4 * index, index)
        data.extend(bytes([len(descriptor)]) + descriptor + b"\x00")
    for index, descriptor in enumerate(definitions):
        struct.pack_into("<I", data, classes_at + 32 * index, strings.index(descriptor))
    return data


def apk(path, entries):
    with ZipFile(path, "w", ZIP_DEFLATED) as archive:
        for name, payload in entries.items():
            archive.writestr(name, payload)
    return path


VERIFIER_PATH = Path(__file__).resolve().parents[2] / "tools/android_plugin_registration.py"
spec = importlib.util.spec_from_file_location("android_plugin_registration", VERIFIER_PATH)
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)


class PluginRegistrationTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "synthetic.apk"

    def assert_registration_missing(self, entries):
        with self.assertRaisesRegex(AssertionError, "missing the GeneratedPluginRegistrant"):
            verifier.verify_plugin_registration(apk(self.path, entries))

    def test_primary_dex_defines_registrant(self):
        artifact = apk(self.path, {"classes.dex": dex(REGISTRANT)})
        self.assertTrue(verifier.verify_plugin_registration(artifact))

    def test_secondary_dex_defines_registrant(self):
        artifact = apk(self.path, {"classes.dex": dex(DECOY), "classes2.dex": dex(REGISTRANT)})
        self.assertTrue(verifier.verify_plugin_registration(artifact))

    def test_reflection_name_is_not_a_definition(self):
        self.assert_registration_missing({"classes.dex": dex(DECOY)})

    def test_nested_dex_is_not_an_application_class(self):
        self.assert_registration_missing(
            {"classes.dex": dex(DECOY), "assets/classes2.dex": dex(REGISTRANT)}
        )
