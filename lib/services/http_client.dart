
import 'package:http/http.dart' as http;
const String kUA='Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1';
/// ALWAYS sends Referer.
Map<String,String> noirHeaders(String referer)=>{
  'User-Agent':kUA,
  'Referer':referer.isEmpty?'https://www.google.com/':referer,
  'Accept':'text/html,application/xhtml+xml,application/json,*/*',
  'Accept-Language':'en-US,en;q=0.9',
};
Future<http.Response?> noirGet(String url,{String referer='',Duration timeout=const Duration(seconds:6)}) async {
  try{
    final r=await http.get(Uri.parse(url),headers:noirHeaders(referer.isEmpty?url:referer)).timeout(timeout);
    if(r.statusCode>=200&&r.statusCode<400) return r;
  }catch(_){}
  return null;
}
