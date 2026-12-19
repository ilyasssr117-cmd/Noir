
class VideoItem {
  final String title; final String url; final String thumb; final String duration;
  final String referer; final int score;
  const VideoItem({required this.title,required this.url,this.thumb='',this.duration='',this.referer='',this.score=0});
  VideoItem withScore(int s)=>VideoItem(title:title,url:url,thumb:thumb,duration:duration,referer:referer,score:s);
  Map<String,dynamic> toJson()=>{'title':title,'url':url,'thumb':thumb,'duration':duration,'referer':referer};
  factory VideoItem.fromJson(Map<String,dynamic> j)=>VideoItem(title:j['title']??'',url:j['url']??'',thumb:j['thumb']??'',duration:j['duration']??'',referer:j['referer']??'');
  String get key => url.split('?').first.toLowerCase();
}
