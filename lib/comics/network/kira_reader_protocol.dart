// Kira v1.7.8, lib/api/api_transport.dart (MIT). The two routes have
// independent availability. Only the built-in iOS reader opts into route 2.
const kiraReaderRouteTwo = [
  'https://mapi.elfgjfghkk.club',
  'https://mapi.fgjfghkkcenter.club',
  'https://mapi.fgjfghkk.club',
];

/// Kira v1.7.8 ApiTransport's public manga reader envelope (MIT).
/// COPY discovery and its account keep their own routes. Reading uses Kira's
/// shared public manga nodes; no COPY or imported-source account token is sent.
const kiraReaderHeaders = <String, String>{
  'Accept': 'application/json',
  'platform': '3',
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 15; 23113RKC6C Build/AQ3A.240812.002; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.6778.200 Mobile Safari/537.36',
  'webp': '1',
  'version': '2024.04.28',
  'X-Requested-With': 'com.manga2020.app',
};

const kiraRouteTwoHeaders = {
  ...kiraReaderHeaders,
  'Content-Encoding': 'gzip, compress, br',
};
