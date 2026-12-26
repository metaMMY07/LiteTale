import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:image/image.dart' as img;
import 'package:wild/comics/network/comic_http.dart';
import 'package:wild/comics/venera/venera_runtime.dart';
import 'package:wild/comics/venera/venera_comic_api.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' as pc;
import 'fixtures/venera_scripts.dart';
import 'package:wild/comics/venera/source_compatibility.dart';
import 'package:wild/services/source_access.dart';
import 'package:wild/comics/venera/venera_account_service.dart';
import 'package:wild/comics/venera/comic_source_registry.dart';
import 'package:wild/comics/domain/comic_library.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real QuickJS imports, awaits HTTP, parses DOM and transforms images',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        r.response.headers.contentType = ContentType.html;
        r.response.write('<main><a href="/chapter">第一话</a></main>');
        await r.response.close();
      });
      final runtime = VeneraRuntime(transport: ComicHttpTransport());
      try {
        final meta = await runtime.load('''class Example extends ComicSource {
name='示例'; key='example'; version='1.0.0';
get baseUrl(){return 'http://127.0.0.1:${server.port}'}
async init(){this.saveData('ready',true)}
settings={language:{default:'cn'}};
comic={loadInfo:async(id)=>{
 const res=await Network.get(this.baseUrl);
 const doc=new HtmlDocument(res.body);
 return new ComicDetails({title:doc.querySelector('a').text,
 chapters:new Map([['1','第一话']]),tags:{'标签':['测试']}});
}};
}''');
        expect(meta['key'], 'example');
        await runtime.initializeSource();
        expect(runtime.data['ready'], true);
        final info = await runtime.call('comic.loadInfo', ['book']);
        expect(info['title'], '第一话');
        expect(info['chapters'], {'1': '第一话'});
        expect(
          runtime.evaluate(
            'Convert.hexEncode(Convert.md5(Convert.encodeUtf8("abc")))',
          ),
          '900150983cd24fb0d6963f7d28e17f72',
        );
        final input = img.Image(width: 2, height: 4, numChannels: 4);
        for (var y = 0; y < 4; y++) {
          for (var x = 0; x < 2; x++) {
            input.setPixelRgba(x, y, y * 60, 0, 0, 255);
          }
        }
        final result = await runtime.transformImage(
          Uint8List.fromList(img.encodePng(input)),
          {
            'modifyImage':
                'let modifyImage=(i)=>{let r=Image.empty(2,4); r.fillImageRangeAt(0,0,i,0,2,2,2); r.fillImageRangeAt(0,2,i,0,0,2,2);return r;}',
          },
        );
        final decoded = img.decodePng(result)!;
        expect(decoded.getPixel(0, 0).r, 120);
        expect(decoded.getPixel(0, 2).r, 0);
      } finally {
        await runtime.close();
        await server.close(force: true);
      }
    },
  );
  testWidgets(
    'provided Baozi source searches, loads its real DOM contract and follows every chapter page',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final base = 'http://127.0.0.1:${server.port}';
      final card =
          '<div class="comics-card"><a href="/comic/book"><amp-img src="$base/cover.png"></amp-img></a><h3>测试作品</h3><div class="tabs"><span>日常</span></div><small>说明</small></div>';
      server.listen((r) async {
        r.response.headers.contentType = ContentType.html;
        if (r.uri.path == '/') {
          r.response.write(
            '<div class="index-recommend-items"><h2 class="catalog-title">首页</h2>$card</div>',
          );
        } else if (r.uri.path == '/search') {
          r.response.write(card);
        } else if (r.uri.path == '/comic/book') {
          r.response.write(
            '<div class="l-content"><div><div><amp-img src="$base/cover.png"></amp-img></div></div></div><h1 class="comics-detail__title">测试作品</h1><h2 class="comics-detail__author">作者</h2><p class="comics-detail__desc">简介</p><div class="tag-list"><span>日常</span></div><div id="chapter-items"><div class="comics-chapters"><a href="/comic/chapter/book/0_0.html"><div><span>第1话</span></div></a></div></div>',
          );
        } else if (r.uri.path.endsWith('_1.html')) {
          r.response.write(
            '<div class="comic-contain">${List.generate(6, (i) => '<amp-img src="$base/img${i + 5}.png"></amp-img>').join()}</div>',
          );
        } else {
          r.response.write(
            '<div class="comic-contain">${List.generate(6, (i) => '<amp-img src="$base/img$i.png"></amp-img>').join()}</div><a id="next-chapter" href="/comic/chapter/book/0_0_1.html">下一页</a>',
          );
        }
        await r.response.close();
      });
      final runtime = VeneraRuntime(transport: ComicHttpTransport());
      try {
        final meta = await runtime.load(compatibleVeneraScript(baoziScript));
        runtime.evaluate(
          'Object.defineProperty(__source,"baseUrl",{get:()=>${jsonEncode(base)}});void 0;',
        );
        runtime.baseUrl = base;
        final api = VeneraComicApi(
          runtime: runtime,
          metadata: meta,
          config: ComicSourceConfig(
            site: const ComicSite('venera_baozi'),
            apiBase: base,
            webBase: base,
          ),
          transport: runtime.transport,
        );
        final found = await api.search('测试');
        expect(found.items.single.pathWord, 'book');
        final detail = await api.loadDetail('book');
        expect(detail.comic.title, '测试作品');
        final catalog = await api.loadChapters('book');
        expect(catalog.items.single.id, '0');
        final chapter = await api.loadChapter('book', '0');
        expect(chapter.pages.length, 11);
        expect(chapter.pages.last.url, '$base/img10.png');
      } finally {
        await runtime.close();
        await server.close(force: true);
      }
    },
  );
  testWidgets(
    'provided JM source decrypts an actual protocol response and supplies all pages plus pixel transform',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final base = 'http://127.0.0.1:${server.port}';
      server.listen((r) async {
        final stamp = (r.headers.value('tokenparam') ?? '').split(',').first;
        final key = Uint8List.fromList(
          utf8.encode(
            md5.convert(utf8.encode('${stamp}185Hcomic3PAPP7R')).toString(),
          ),
        );
        final value =
            r.uri.path == '/album'
                ? {
                  'name': '测试作品',
                  'author': ['作者'],
                  'series': [],
                  'tags': [],
                  'addtime': 0,
                }
                : {'images': List.generate(29, (i) => '$i.webp')};
        final cipher = pc.PaddedBlockCipher('AES/ECB/PKCS7')..init(
          true,
          pc.PaddedBlockCipherParameters(pc.KeyParameter(key), null),
        );
        final encrypted = cipher.process(
          Uint8List.fromList(utf8.encode(jsonEncode(value))),
        );
        r.response.headers.contentType = ContentType.json;
        r.response.write(
          jsonEncode({'code': 200, 'data': base64Encode(encrypted)}),
        );
        await r.response.close();
      });
      final runtime = VeneraRuntime(transport: ComicHttpTransport());
      try {
        final meta = await runtime.load(jmScript);
        runtime.evaluate(
          'Object.defineProperty(__source,"baseUrl",{get:()=>${jsonEncode(base)}});void 0;',
        );
        runtime.baseUrl = base;
        final api = VeneraComicApi(
          runtime: runtime,
          metadata: meta,
          config: ComicSourceConfig(
            site: const ComicSite('venera_jm'),
            apiBase: base,
            webBase: base,
          ),
          transport: runtime.transport,
        );
        final detail = await api.loadDetail('500000');
        expect(detail.comic.title, '测试作品');
        final chapter = await api.loadChapter('500000', '500000');
        expect(chapter.pages.length, 29);
        final config = await runtime.imageConfig(
          '$base/500000/00001.webp',
          '500000',
          '500000',
        );
        final input = img.Image(width: 2, height: 32, numChannels: 4);
        for (var y = 0; y < 32; y++) {
          for (var x = 0; x < 2; x++) {
            input.setPixelRgba(x, y, y * 5, 0, 0, 255);
          }
        }
        final result = await runtime.transformImage(
          Uint8List.fromList(img.encodePng(input)),
          config,
        );
        runtime.releaseConfig(config);
        final image = img.decodePng(result)!;
        expect(image.width, 2);
        expect(image.height, 32);
        expect(image.getPixel(0, 0).r, greaterThan(0));
      } finally {
        await runtime.close();
        await server.close(force: true);
      }
    },
  );
  testWidgets(
    'concurrent challenges keep exact request identity and settings and cookies stay scoped',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final base = 'http://127.0.0.1:${server.port}';
      server.listen((request) async {
        await Future<void>.delayed(
          Duration(milliseconds: request.uri.path == '/one' ? 80 : 5),
        );
        request.response.statusCode = 403;
        request.response.headers.set('cf-mitigated', 'challenge');
        request.response.write('<html>Just a moment...</html>');
        await request.response.close();
      });
      final runtime = VeneraRuntime(
        transport: ComicHttpTransport(),
        sourceId: 'venera_scope',
        sourceRevision: 17,
      );
      try {
        final meta = await runtime.load('''class Scope extends ComicSource {
name='隔离测试';key='scope';version='1';
get baseUrl(){return this.loadData('base') ?? ${jsonEncode(base)}}
settings={change:{type:'callback',callback:()=>this.saveData('base','https://new.example')}};
comic={loadInfo:async(id)=>await Network.get(this.baseUrl+'/'+id),
loadChapterComments:async(id,ep,page)=>({comments:[{id:ep,userName:'读者',content:ep}],maxPage:1})};
}''');
        Future<SourceAccessIssue> failure(String id) async {
          try {
            await runtime.call('comic.loadInfo', [id]);
            throw StateError('expected challenge');
          } on SourceAccessException catch (e) {
            return e.issue;
          }
        }

        final issues = await Future.wait([failure('one'), failure('two')]);
        expect(issues.map((e) => e.target.path), ['/one', '/two']);
        expect(
          issues.every(
            (e) => e.sourceId == 'venera_scope' && e.sourceRevision == 17,
          ),
          true,
        );
        runtime.evaluate('''Network.setCookies('https://example.test/a',[
{name:'parent',value:'yes',domain:'.example.test',path:'/a',secure:true},
{name:'host',value:'only',path:'/',secure:true}]);void 0;''');
        final child =
            runtime.evaluate(
                  "__plain(Network.getCookies('https://child.example.test/a/book'))",
                )
                as List;
        expect(child.map((e) => e['name']), ['parent']);
        expect(
          runtime.evaluate(
            "__plain(Network.getCookies('https://child.example.test/another'))",
          ),
          isEmpty,
        );
        expect(
          runtime.evaluate(
            "__plain(Network.getCookies('https://other.test/a/book'))",
          ),
          isEmpty,
        );
        expect(
          runtime.evaluate(
            "__plain(Network.getCookies('http://child.example.test/a/book'))",
          ),
          isEmpty,
        );
        runtime.evaluate(
          "globalThis.__docs=Array.from({length:12},(_,i)=>new HtmlDocument('<b>'+i+'</b>'));void 0;",
        );
        expect(runtime.evaluate("__docs[0].querySelector('b').text"), '0');
        runtime.evaluate('__docs.forEach(d=>d.dispose());void 0;');
        var changed = 0;
        runtime.onSettingsChanged = () => changed++;
        await runtime.call('settings.change.callback');
        expect(runtime.baseUrl, 'https://new.example');
        expect(runtime.settingsRevision, 1);
        expect(changed, 1);
        final api = VeneraComicApi(
          runtime: runtime,
          metadata: meta,
          config: ComicSourceConfig(
            site: const ComicSite('venera_scope'),
            apiBase: base,
            webBase: base,
          ),
          transport: runtime.transport,
        );
        final comments = await api.loadChapterComments('book', 'chapter2');
        expect(comments.chapterId, 'chapter2');
        expect(comments.items.single.text, 'chapter2');
        expect(comments.hasMore, false);
      } finally {
        await runtime.close();
        await server.close(force: true);
      }
    },
  );
  testWidgets(
    'source explore variants, dynamic options and failed login keep native contract',
    (tester) async {
      final messages = <String>[];
      final runtime = VeneraRuntime(
        transport: ComicHttpTransport(),
        onUi: (m) {
          messages.add('${m['function']}');
          return m['function'] == 'showLoading' ? 41 : null;
        },
      );
      try {
        final meta = await runtime.load('''class Options extends ComicSource {
name='选项测试';key='options';version='1';baseUrl='https://example.test';
explore=[{title:'首页',type:'singlePageWithMultiPart',load:async(page)=>{if(page!==null)throw 'expected null';return {首页:[new Comic({id:'a',title:'A'})]}}},
{title:'列表',type:'multiPageComicList',load:async(page)=>({comics:[new Comic({id:'b',title:'B'})],maxPage:1})},
{title:'混合',type:'mixed',load:async(index)=>{if(index!==0)throw 'expected index';return {data:[{title:'分组',comics:[new Comic({id:'c',title:'C'})]}]}}}];
search={optionList:[{label:'排序',options:['new-最新','hot-热门']}],load:async(q,options,page)=>({comics:[new Comic({id:'search',title:options.join(',')})],maxPage:1})};
category={parts:[{categories:['分类A'],categoryParams:['a']}]};
categoryComics={optionLoader:async(c,p)=>[{label:'状态',options:['all-全部','done-完结']}],load:async(c,p,options,page)=>({comics:[new Comic({id:'cat',title:options.join(',')})],maxPage:1})};
account={login:async()=>false,logout:()=>{}};
}''');
        const config = ComicSourceConfig(
          site: ComicSite('venera_options'),
          apiBase: 'https://example.test',
          webBase: 'https://example.test',
        );
        final api = VeneraComicApi(
          runtime: runtime,
          metadata: meta,
          config: config,
          transport: runtime.transport,
        );
        final home = await api.loadHome();
        expect(home.sections.expand((s) => s.items).map((e) => e.pathWord), [
          'a',
          'b',
          'c',
        ]);
        expect((await api.search('query')).items.single.title, 'new');
        expect(
          (await api.searchWithOptions(
            'query',
            options: {'0': 'hot'},
          )).items.single.title,
          'hot',
        );
        final groups = await api.loadSourceCategoryOptions('a');
        expect(groups.single.initialValue, 'all');
        final category = await api.discover(
          const ComicDiscoverQuery(theme: 'a', sourceOptions: {'0': 'done'}),
        );
        expect(category.items.single.title, 'done');
        expect(category.hasMore, false);
        final account = VeneraAccountService(
          runtime: runtime,
          api: api,
          config: config,
          transport: runtime.transport,
        );
        await expectLater(
          account.loginWithPassword(username: 'name', password: 'wrong'),
          throwsA(isA<ComicException>()),
        );
        expect(account.isLoggedIn, false);
        expect(
          runtime.evaluate(
            "globalThis.__loading=UI.showLoading(null); typeof __loading",
          ),
          'number',
        );
      } finally {
        await runtime.close();
      }
      expect(messages, ['showLoading', 'cancelLoading']);
    },
  );
  testWidgets(
    'native source registry imports without init, isolates persisted cookies and page bookmarks',
    (tester) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final base = 'http://127.0.0.1:${server.port}';
      final initCounts = <String, int>{};
      server.listen((r) async {
        r.response.headers.contentType = ContentType.json;
        if (r.uri.path == '/init') {
          final key = r.uri.queryParameters['key']!;
          initCounts[key] = (initCounts[key] ?? 0) + 1;
          r.response.cookies.add(Cookie('auth', key)..path = '/');
          r.response.write('{}');
        } else {
          r.response.write(
            jsonEncode({'cookie': r.headers.value('cookie') ?? ''}),
          );
        }
        await r.response.close();
      });
      final folder = await Directory.systemTemp.createTemp(
        'litetale_source_registry_',
      );
      final registry = ComicSourceRegistry(
        directory: Directory('${folder.path}/sources'),
      );
      final opened = <OpenComicSource>[];
      String script(String key) => '''class Store extends ComicSource {
name='Store $key';key='store_$key';version='1';baseUrl=${jsonEncode(base)};
init=async()=>{if(!Network.getCookies(this.baseUrl).some(c=>c.name==='auth')) await Network.get(this.baseUrl+'/init?key=$key')};
comic={loadInfo:async(id)=>new ComicDetails({title:JSON.parse((await Network.get(this.baseUrl+'/detail')).body).cookie,chapters:new Map([['ch','第1话']])}),loadEp:async()=>({images:[this.baseUrl+'/1.png',this.baseUrl+'/2.png',this.baseUrl+'/3.png']})};
}''';
      try {
        final a = (await registry.importText(script('a'))).single;
        final b = (await registry.importText(script('b'))).single;
        expect(initCounts, isEmpty);
        final sourceA = await registry.open(a);
        opened.add(sourceA);
        final sourceB = await registry.open(b);
        opened.add(sourceB);
        expect(
          (await sourceA.repository.detail('same-book')).comic.title,
          'auth=a',
        );
        expect(
          (await sourceB.repository.detail('same-book')).comic.title,
          'auth=b',
        );
        final progress = ComicProgress(
          site: sourceA.repository.config.site,
          comicId: 'same-book',
          comicTitle: 'Test',
          coverUrl: '',
          chapterId: 'ch',
          chapterName: '第1话',
          groupId: 'default',
          pageIndex: 2,
          pageCount: 3,
          updatedAt: DateTime.now(),
        );
        await sourceA.repository.togglePageBookmark(progress);
        expect(sourceB.repository.pageBookmarks('same-book'), isEmpty);
        await sourceA.close();
        opened.remove(sourceA);
        final reloaded = ComicSourceRegistry(
          directory: Directory('${folder.path}/sources'),
        );
        await reloaded.ensureLoaded();
        expect(reloaded.entries.length, 2);
        final reopened = await reloaded.open(
          reloaded.entries.firstWhere((e) => e.key == 'store_a'),
        );
        opened.add(reopened);
        expect(
          (await reopened.repository.detail('same-book')).comic.title,
          'auth=a',
        );
        expect(initCounts['a'], 1);
        expect(
          reopened.repository.pageBookmarks('same-book').single.location.pageIndex,
          2,
        );
        final inspector = VeneraRuntime(
          transport: ComicHttpTransport(),
          inspectionOnly: true,
        );
        try {
          await inspector.load(script('denied'));
          await expectLater(inspector.call('init'), throwsA(anything));
          expect(initCounts.containsKey('denied'), false);
        } finally {
          await inspector.close();
        }
      } finally {
        for (final source in opened) {
          await source.close();
        }
        registry.dispose();
        await server.close(force: true);
        await folder.delete(recursive: true);
      }
    },
  );
}
