
import 'dart:async'; import 'dart:convert';
import 'package:html/parser.dart' as hp;
import '../models/video_item.dart';
import 'sources.dart'; import 'http_client.dart';

class SearchService {
  static final SearchService instance=SearchService._(); SearchService._();
  final List<SourceDef> sources=buildSources();
  final Map<String,List<VideoItem>> _cache={};
  int _generation=0;

  static const _noResult=['no results found','no result found','0 results','nothing found','no videos found','no video found','aucun résultat','sin resultados','keine ergebnisse','nenhum resultado','nessun risultato','geen resultaten','ничего не найдено','لا توجد نتائج','sonuç bulunamadı','brak wyników'];
  static const _noise=['recommended','related videos','trending','popular videos','random videos','suggested','you may also like','more videos'];
  static const _stop={'the','a','an','of','to','in','on','and','or','with','for'};

  int score(String title,String slug,String query){
    final t=title.toLowerCase(), q=query.trim().toLowerCase();
    if(q.isEmpty) return 1;
    if(t==q) return 1000;
    if(t.contains(q)) return 900;
    final words=q.split(RegExp(r'\s+')).where((w)=>w.length>1).toList();
    if(words.isEmpty) return 1;
    final inOrder=words.join(' ');
    if(t.contains(inOrder)) return 800;
    final hits=words.where((w)=>t.contains(w)||slug.contains(w)).length;
    if(hits==words.length) return 600+hits;
    if(hits>0) return 100+hits*10;
    return 0;
  }
  bool relevant(String title,String url,String query){
    if(query.trim().isEmpty) return true;
    final words=query.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w)=>w.length>2&&!_stop.contains(w)).toList();
    if(words.isEmpty) return true;
    final hay='${title.toLowerCase()} ${url.toLowerCase()}';
    // foot/feet variants
    bool hit(String w)=>hay.contains(w)||(w=='feet'&&hay.contains('foot'))||(w=='foot'&&hay.contains('feet'));
    return words.any(hit);
  }

  List<VideoItem> parsePage(String body,String pageUrl,String query){
    final low=body.toLowerCase();
    for(final p in _noResult){ if(low.contains(p)) return const []; }
    // JSON APIs (eporner etc.)
    if(body.trimLeft().startsWith('{')){
      try{
        final j=jsonDecode(body);
        final list=(j['videos']??j['results']??[]) as List;
        final out=<VideoItem>[];
        for(final v in list){
          if(v is! Map) continue;
          final title=(v['title']??'').toString();
          final url=(v['url']??v['link']??'').toString();
          if(title.isEmpty||url.isEmpty) continue;
          if(!relevant(title,url,query)) continue;
          out.add(VideoItem(title:title,url:url,thumb:(v['default_thumb']?['src']??v['thumb']??'').toString(),duration:(v['length_min']??v['duration']??'').toString(),referer:pageUrl,score:score(title,url,query)));
        }
        return out;
      }catch(_){ return const []; }
    }
    final doc=hp.parse(body);
    final out=<VideoItem>[]; final seen=<String>{};
    for(final a in doc.querySelectorAll('a[href]')){
      final href=a.attributes['href']??'';
      if(href.isEmpty||href.startsWith('#')||href.startsWith('javascript')) continue;
      final img=a.querySelector('img');
      if(img==null) continue;
      var title=(a.attributes['title']??img.attributes['alt']??a.text).trim().replaceAll(RegExp(r'\s+'),' ');
      if(title.length<4) continue;
      final tl=title.toLowerCase();
      if(_noise.any((n)=>tl==n)) continue;
      String url;
      try{ url=Uri.parse(pageUrl).resolve(href).toString(); }catch(_){ continue; }
      final ul=url.toLowerCase();
      if(ul.contains('/tag/')||ul.contains('/category/')||ul.contains('/categories/')||ul.contains('/model/')||ul.contains('/models/')||ul.contains('/channel/')||ul.contains('/pornstar')) continue;
      if(!relevant(title,url,query)) continue;
      var thumb=img.attributes['data-src']??img.attributes['data-original']??img.attributes['src']??'';
      if(thumb.startsWith('//')) thumb='https:$thumb';
      if(thumb.startsWith('/')) { try{ thumb=Uri.parse(pageUrl).resolve(thumb).toString(); }catch(_){} }
      if(thumb.contains('blank')||thumb.endsWith('.gif')&&thumb.contains('1x1')) thumb='';
      final parentText=a.parent?.text??'';
      final dm=RegExp(r'(\d{1,2}:\d{2}(?::\d{2})?)').firstMatch(parentText);
      final item=VideoItem(title:title,url:url,thumb:thumb,duration:dm?.group(1)??'',referer:pageUrl,score:score(title,url,query));
      if(seen.add(item.key)) out.add(item);
      if(out.length>=40) break;
    }
    return out;
  }

  Future<List<VideoItem>> _fetchSource(SourceDef s,String query) async {
    for(final url in s.urlsFor(query)){
      final r=await noirGet(url,referer:url,timeout:Duration(seconds:s.primary?7:5));
      if(r==null) continue;
      final items=parsePage(r.body,url,query);
      if(items.isNotEmpty) return items;
      // empty/no-result: try next template only for generic sources
      if(s.primary) break;
    }
    return const [];
  }

  /// Fast streaming search: parallel batches, early results, exact phrase first.
  Stream<List<VideoItem>> searchStream(String query) async* {
    final gen=++_generation;
    final key=query.trim().toLowerCase();
    if(_cache.containsKey(key)){ yield _cache[key]!; return; }
    final merged=<String,VideoItem>{};
    List<VideoItem> snapshot(){
      final l=merged.values.toList()..sort((a,b)=>b.score.compareTo(a.score));
      return l.take(240).toList();
    }
    const batch=28;
    for(var i=0;i<sources.length;i+=batch){
      if(gen!=_generation) return;
      final slice=sources.sublist(i,i+batch>sources.length?sources.length:i+batch);
      final results=await Future.wait(slice.map((s)=>_fetchSource(s,query)));
      if(gen!=_generation) return;
      var changed=false;
      for(final list in results){ for(final v in list){ if(!merged.containsKey(v.key)){ merged[v.key]=v; changed=true; } } }
      if(changed) yield snapshot();
      if(merged.length>=240 && i>batch*3) break;
    }
    final fin=snapshot();
    _cache[key]=fin;
    yield fin;
  }
  void cancelSearch()=>_generation++;
  void clearCache()=>_cache.clear();
}
