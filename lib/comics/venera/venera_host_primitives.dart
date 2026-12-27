// Adapted from VeneraX 5fcdb979 (GPL-3.0); see THIRD_PARTY_NOTICES.md.
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:enough_convert/enough_convert.dart';
import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' as dom;
import 'package:pointycastle/api.dart';
import 'package:pointycastle/asn1/asn1_parser.dart';
import 'package:pointycastle/asn1/primitives/asn1_integer.dart';
import 'package:pointycastle/asn1/primitives/asn1_sequence.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:pointycastle/asymmetric/pkcs1.dart';
import 'package:pointycastle/asymmetric/rsa.dart';
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/cbc.dart';
import 'package:pointycastle/block/modes/cfb.dart';
import 'package:pointycastle/block/modes/ecb.dart';
import 'package:pointycastle/block/modes/ofb.dart';

class VeneraHostPrimitives {
  final _documents = <int, DocumentWrapper>{};
  final _documentSizes = <int, int>{};
  void clear() {
    _documents.clear();
    _documentSizes.clear();
  }

  DocumentWrapper _document(dynamic key) {
    final document = _documents.remove(key);
    if (document == null) throw StateError('HTML 文档已释放，请重新解析后查询');
    _documents[key] = document;
    return document;
  }

  Object? handleHtmlCallback(Map<String, dynamic> data) {
    switch (data["function"]) {
      case "parse":
        final raw = data['data'];
        final docKey = data['key'];
        if (raw is! String) {
          throw const FormatException('HTML 文档内容必须是字符串');
        }
        if (docKey is! int) {
          throw const FormatException('HTML 文档句柄必须是整数');
        }
        final size = raw.length * 2;
        if (size > 32 * 1024 * 1024) {
          throw const FormatException('HTML 文档超过大小上限');
        }
        _documents.remove(docKey);
        _documentSizes.remove(docKey);
        // Upstream keeps only nine documents. Keep a much larger bounded LRU
        // so normal multi-page chapters do not invalidate recent DOM handles.
        // An explicitly reused expired handle gets a readable error from
        // _document rather than a null assertion crash.
        while (_documents.isNotEmpty &&
            (_documents.length >= 256 ||
                size + _documentSizes.values.fold<int>(0, (a, b) => a + b) >
                    32 * 1024 * 1024)) {
          final oldest = _documents.keys.first;
          _documents.remove(oldest);
          _documentSizes.remove(oldest);
        }
        _documentSizes[docKey] = size;
        _documents[docKey] = DocumentWrapper.parse(raw);
        return null;
      case "querySelector":
        var key = data["key"];
        return _document(key).querySelector(data["query"]);
      case "querySelectorAll":
        var key = data["key"];
        return _document(key).querySelectorAll(data["query"]);
      case "getText":
        return _document(data["doc"]).elementGetText(data["key"]);
      case "getAttributes":
        var res = _document(data["doc"]).elementGetAttributes(data["key"]);
        return res;
      case "dom_querySelector":
        var doc = _document(data["doc"]);
        return doc.elementQuerySelector(data["key"], data["query"]);
      case "dom_querySelectorAll":
        var doc = _document(data["doc"]);
        return doc.elementQuerySelectorAll(data["key"], data["query"]);
      case "getChildren":
        var doc = _document(data["doc"]);
        return doc.elementGetChildren(data["key"]);
      case "getNodes":
        var doc = _document(data["doc"]);
        return doc.elementGetNodes(data["key"]);
      case "getInnerHTML":
        var doc = _document(data["doc"]);
        return doc.elementGetInnerHTML(data["key"]);
      case "getParent":
        var doc = _document(data["doc"]);
        return doc.elementGetParent(data["key"]);
      case "node_text":
        return _document(data["doc"]).nodeGetText(data["key"]);
      case "node_type":
        return _document(data["doc"]).nodeType(data["key"]);
      case "node_to_element":
      case "node_toElement":
        return _document(data["doc"]).nodeToElement(data["key"]);
      case "dispose":
        var docKey = data["key"];
        _documents.remove(docKey);
        _documentSizes.remove(docKey);
        return null;
      case "getClassNames":
        return _document(data["doc"]).getClassNames(data["key"]);
      case "getId":
        return _document(data["doc"]).getId(data["key"]);
      case "getLocalName":
        return _document(data["doc"]).getLocalName(data["key"]);
      case "getElementById":
        return _document(data["key"]).getElementById(data["id"]);
      case "getPreviousSibling":
        return _document(data["doc"]).getPreviousSibling(data["key"]);
      case "getNextSibling":
        return _document(data["doc"]).getNextSibling(data["key"]);
    }
    return null;
  }

  Object? convert(Map<String, dynamic> data) {
    String type = data["type"];
    var value = data["value"];
    bool isEncode = data["isEncode"];
    try {
      switch (type) {
        case "utf8":
          return isEncode ? utf8.encode(value) : utf8.decode(value);
        case "gbk":
          final codec = const GbkCodec();
          return isEncode
              ? Uint8List.fromList(codec.encode(value))
              : codec.decode(value);
        case "base64":
          return isEncode ? base64Encode(value) : base64Decode(value);
        case "md5":
          return Uint8List.fromList(md5.convert(value).bytes);
        case "sha1":
          return Uint8List.fromList(sha1.convert(value).bytes);
        case "sha256":
          return Uint8List.fromList(sha256.convert(value).bytes);
        case "sha512":
          return Uint8List.fromList(sha512.convert(value).bytes);
        case "hmac":
          var key = data["key"];
          var hash = data["hash"];
          var hmac = Hmac(switch (hash) {
            "md5" => md5,
            "sha1" => sha1,
            "sha256" => sha256,
            "sha512" => sha512,
            _ => throw "Unsupported hash: $hash",
          }, key);
          if (data['isString'] == true) {
            return hmac.convert(value).toString();
          } else {
            return Uint8List.fromList(hmac.convert(value).bytes);
          }
        case "aes-ecb":
          var key = data["key"];
          var cipher = ECBBlockCipher(AESEngine());
          cipher.init(isEncode, KeyParameter(key));
          return _processBlockCipher(cipher, value);
        case "aes-cbc":
          var key = data["key"];
          var iv = data["iv"];
          var cipher = CBCBlockCipher(AESEngine());
          cipher.init(isEncode, ParametersWithIV(KeyParameter(key), iv));
          return _processBlockCipher(cipher, value);
        case "aes-cfb":
          var key = data["key"];
          var iv = data["iv"];
          var blockSize = data["blockSize"];
          if (blockSize is! int || blockSize <= 0 || blockSize > 16) {
            throw const FormatException('Invalid AES-CFB blockSize');
          }
          var cipher = CFBBlockCipher(AESEngine(), blockSize);
          cipher.init(isEncode, ParametersWithIV(KeyParameter(key), iv));
          return _processBlockCipher(cipher, value);
        case "aes-ofb":
          var key = data["key"];
          var iv = data["iv"];
          var blockSize = data["blockSize"];
          if (blockSize is! int || blockSize <= 0 || blockSize > 16) {
            throw const FormatException('Invalid AES-OFB blockSize');
          }
          var cipher = OFBBlockCipher(AESEngine(), blockSize);
          cipher.init(
            isEncode,
            iv != null ? ParametersWithIV(KeyParameter(key), iv) : KeyParameter(key),
          );
          return _processBlockCipher(cipher, value);
        case "rsa":
          if (!isEncode) {
            var key = data["key"];
            final cipher = PKCS1Encoding(RSAEngine());
            cipher.init(
              false,
              PrivateKeyParameter<RSAPrivateKey>(_parsePrivateKey(key)),
            );
            return _processInBlocks(cipher, value);
          }
          return null;
        default:
          return value;
      }
    } catch (e) {
      throw FormatException("Venera convert $type failed: $e");
    }
  }

  RSAPrivateKey _parsePrivateKey(String privateKeyString) {
    List<int> privateKeyDER = base64Decode(privateKeyString);
    var asn1Parser = ASN1Parser(privateKeyDER as Uint8List);
    final topLevelSeq = asn1Parser.nextObject() as ASN1Sequence;
    final privateKey = topLevelSeq.elements![2];

    asn1Parser = ASN1Parser(privateKey.valueBytes!);
    final pkSeq = asn1Parser.nextObject() as ASN1Sequence;

    final modulus = pkSeq.elements![1] as ASN1Integer;
    final privateExponent = pkSeq.elements![3] as ASN1Integer;
    final p = pkSeq.elements![4] as ASN1Integer;
    final q = pkSeq.elements![5] as ASN1Integer;

    return RSAPrivateKey(
      modulus.integer!,
      privateExponent.integer!,
      p.integer!,
      q.integer!,
    );
  }

  Uint8List _processBlockCipher(BlockCipher cipher, Uint8List value) {
    final blockSize = cipher.blockSize;
    if (blockSize <= 0 || value.length % blockSize != 0) {
      throw FormatException(
        'Input length (${value.length}) must be a multiple of block size $blockSize',
      );
    }
    var offset = 0;
    final result = Uint8List(value.length);
    while (offset < value.length) {
      final processed = cipher.processBlock(value, offset, result, offset);
      if (processed <= 0) {
        throw const FormatException('Block cipher made no progress');
      }
      offset += processed;
    }
    return result;
  }

  Uint8List _processInBlocks(AsymmetricBlockCipher engine, Uint8List input) {
    if (engine.inputBlockSize <= 0 || engine.outputBlockSize <= 0) {
      throw const FormatException('Invalid RSA block size');
    }
    final numBlocks =
        input.length ~/ engine.inputBlockSize +
        ((input.length % engine.inputBlockSize != 0) ? 1 : 0);

    final output = Uint8List(numBlocks * engine.outputBlockSize);

    var inputOffset = 0;
    var outputOffset = 0;
    while (inputOffset < input.length) {
      final chunkSize =
          (inputOffset + engine.inputBlockSize <= input.length)
              ? engine.inputBlockSize
              : input.length - inputOffset;

      outputOffset += engine.processBlock(
        input,
        inputOffset,
        chunkSize,
        output,
        outputOffset,
      );

      inputOffset += chunkSize;
    }

    return (output.length == outputOffset)
        ? output
        : output.sublist(0, outputOffset);
  }
}

class DocumentWrapper {
  final dom.Document doc;

  DocumentWrapper.parse(String doc) : doc = html.parse(doc);

  static const int _maxHandles = 200000;

  var elements = <dom.Element>[];

  var nodes = <dom.Node>[];

  int _addElement(dom.Element element) {
    if (elements.length >= _maxHandles) {
      throw const FormatException('HTML 元素句柄数量超过上限');
    }
    elements.add(element);
    return elements.length - 1;
  }

  int _addNode(dom.Node node) {
    if (nodes.length >= _maxHandles) {
      throw const FormatException('HTML 节点句柄数量超过上限');
    }
    nodes.add(node);
    return nodes.length - 1;
  }

  dom.Element _element(int key) {
    if (key < 0 || key >= elements.length) {
      throw const FormatException('HTML 元素句柄无效');
    }
    return elements[key];
  }

  dom.Node _node(int key) {
    if (key < 0 || key >= nodes.length) {
      throw const FormatException('HTML 节点句柄无效');
    }
    return nodes[key];
  }

  int? querySelector(String query) {
    var element = doc.querySelector(query);
    if (element == null) return null;
    return _addElement(element);
  }

  List<int> querySelectorAll(String query) {
    var res = doc.querySelectorAll(query);
    var keys = <int>[];
    for (var element in res) {
      keys.add(_addElement(element));
    }
    return keys;
  }

  String? elementGetText(int key) {
    return _element(key).text;
  }

  Map<String, String> elementGetAttributes(int key) {
    return _element(key).attributes.map(
      (key, value) => MapEntry(key.toString(), value),
    );
  }

  String? elementGetInnerHTML(int key) {
    return _element(key).innerHtml;
  }

  int? elementGetParent(int key) {
    var res = _element(key).parent;
    if (res == null) return null;
    return _addElement(res);
  }

  int? elementQuerySelector(int key, String query) {
    var res = _element(key).querySelector(query);
    if (res == null) return null;
    return _addElement(res);
  }

  List<int> elementQuerySelectorAll(int key, String query) {
    var res = _element(key).querySelectorAll(query);
    var keys = <int>[];
    for (var element in res) {
      keys.add(_addElement(element));
    }
    return keys;
  }

  List<int> elementGetChildren(int key) {
    var res = _element(key).children;
    var keys = <int>[];
    for (var element in res) {
      keys.add(_addElement(element));
    }
    return keys;
  }

  List<int> elementGetNodes(int key) {
    var res = _element(key).nodes;
    var keys = <int>[];
    for (var node in res) {
      keys.add(_addNode(node));
    }
    return keys;
  }

  String? nodeGetText(int key) {
    return _node(key).text;
  }

  String nodeType(int key) {
    return switch (_node(key).nodeType) {
      dom.Node.ELEMENT_NODE => "element",
      dom.Node.TEXT_NODE => "text",
      dom.Node.COMMENT_NODE => "comment",
      dom.Node.DOCUMENT_NODE => "document",
      _ => "unknown",
    };
  }

  int? nodeToElement(int key) {
    final node = _node(key);
    if (node is dom.Element) {
      return _addElement(node);
    }
    return null;
  }

  List<String> getClassNames(int key) {
    return _element(key).classes.toList();
  }

  String? getId(int key) {
    return _element(key).id;
  }

  String? getLocalName(int key) {
    return _element(key).localName;
  }

  int? getElementById(String id) {
    var element = doc.getElementById(id);
    if (element == null) return null;
    return _addElement(element);
  }

  int? getPreviousSibling(int key) {
    var res = _element(key).previousElementSibling;
    if (res == null) return null;
    return _addElement(res);
  }

  int? getNextSibling(int key) {
    var res = _element(key).nextElementSibling;
    if (res == null) return null;
    return _addElement(res);
  }
}
