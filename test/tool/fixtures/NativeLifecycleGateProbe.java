package com.iqtunnel.xray;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;
public final class NativeLifecycleGateProbe {
  static int n;
  static void check(boolean ok){n++;if(!ok)throw new AssertionError("fixture "+n);}
  public static void main(String[] args)throws Exception {
    for(int i=0;i<1000;i++){
      var g=new NativeLifecycleGate<Object>();
      Object oldService=new Object(),newService=new Object();
      var old=g.claim(oldService,1);
      check(old!=null&&g.owns(old));
      check(g.claim(newService,2)==null);
      check(!g.release(old,false)&&g.owns(old));
      check(g.claim(newService,3)==null);
      check(g.release(old,true)&&g.isVacant());
      var fresh=g.claim(newService,4);
      check(fresh!=null&&g.owns(fresh));
      final AtomicBoolean stale=new AtomicBoolean(true);
      Thread t=new Thread(()->stale.set(g.release(old,true)));t.start();t.join();
      check(!stale.get()&&g.owns(fresh));
      check(!g.owns(old)&&g.claim(oldService,2)==null);
      check(g.release(fresh,true)&&g.isVacant());
      check(g.claim(oldService,4)==null);
    }
    System.out.println("NATIVE_OWNER_STALE_DESTROY_PASS assertions="+n);
  }
}
