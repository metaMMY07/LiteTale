import '../domain/comic_models.dart';

Map<String, String> comicPublicHeaders(ComicSourceConfig config) => {
  'Accept': 'application/json',
  'Content-Type': 'application/x-www-form-urlencoded',
  'platform': '${config.platform}',
  'version': config.version,
  'webp': 'true',
  'region': config.region,
  'User-Agent': config.userAgent,
  'Origin': config.webBase,
  'Referer': '${config.webBase}/',
};

Map<String, String> comicAccountHeaders(
  ComicSourceConfig config,
  String token,
) => {...comicPublicHeaders(config), 'Authorization': 'Token $token'};

Map<String, String> comicImageHeaders(ComicSourceConfig config) => {
  'User-Agent': config.userAgent,
  'Accept': 'image/avif,image/webp,image/*,*/*;q=0.8',
  'Referer': '${config.webBase}/',
};

Map<String, String> comicLoginHeaders(ComicSourceConfig config) => {
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Safari/537.36',
  'Accept': 'application/json, text/plain, */*',
  'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
  'platform': '2',
  'Origin': config.webBase,
  'Referer': '${config.webBase}/web/login/loginByAccount?url=person%2Fhome',
  'Cookie': 'webp=1',
};
