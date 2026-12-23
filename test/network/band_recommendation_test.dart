import 'package:flutter_test/flutter_test.dart';
import 'package:iq_tunnel/network/band_recommendation.dart';

void main() {
 test('comparison requires matched, repeated and valid band measurements', () {
 final now=DateTime.utc(2026,12,22,12);
 const b='LTE CA B3+B7', c='LTE B1';
 BandSample sample(String g,int n,{String ctx='same',double? mbps=90,double loss=0,double latency=35}) =>
  BandSample(ctx,g,'r$n',now.subtract(Duration(minutes:n*6)),
    rsrp:-100,rsrq:-12,sinr:14,mbps:mbps,latencyMs:latency,lossPercent:loss);
 List<BandEvidence> rank(List<BandSample> a)=>rankObservedBands(a,now:now,context:'same',baseline:b);
 final base=[for(var i=1;i<=3;i++) sample(b,i,mbps:9,latency:90,loss:3)];
 final alt=[for(var i=1;i<=3;i++) sample(c,i)];
 void check(bool ok){if(!ok) throw StateError('fixture failure');}
 check(rank([...base,...alt]).single.recommended);
 check(rank([...base,...alt.take(2)]).single.advantage==null);
 check(rank([...base,...alt,sample(c,1)]).single.pairedRounds==2);
 check(rank([...base,...alt,sample('unknown-context',1,ctx:'other')]).length==1);
 check(!rank([...base,...[for(var i=1;i<=3;i++) sample(c,i,loss:8)]]).single.recommended);
 check(rank([...base,...[for(var i=1;i<=3;i++) sample(c,i,mbps:null)]]).single.advantage==null);
 check(!rank([...base]).any((x)=>x.recommended));
 check(!rank([...base,...[sample(c,1,mbps:9,latency:90,loss:3),...alt.skip(1)]]).single.recommended);
 check(!rankObservedBands([...base,...alt],now:now.add(Duration(minutes:30)),context:'same',baseline:b).single.recommended);
 check(rank([...base,...[for(var i=1;i<=3;i++) sample(c,i,mbps:double.nan)]]).single.advantage==null);
 check(rankObservedBands([...base,...alt],now:now.subtract(Duration(minutes:30)),context:'same',baseline:b).isEmpty);
 });
}
