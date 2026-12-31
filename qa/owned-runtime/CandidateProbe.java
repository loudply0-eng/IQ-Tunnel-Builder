package org.example.iqtunnelruntimeqa;

import android.app.Activity;
import android.app.Instrumentation;
import android.app.UiAutomation;
import android.content.Context;
import android.content.Intent;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.os.Bundle;
import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;
import android.util.Base64;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import java.security.cert.CertificateFactory;
import java.util.*;
import java.util.regex.*;
import javax.net.ssl.*;

/** Disposable test client and visible UI driver only. No app internals or privileges. */
public class CandidateProbe extends Instrumentation {
    private static final String APP = "com.iqtunnel.iq_tunnel";
    private static final String HOST = "fixture.invalid";
    private static final byte[] TARGET = {(byte)192,0,2,42};
    private static final int PORT = 443, SIZE = 65536;
    private Bundle arguments;
    private String connectStage="connect_precondition";
    @Override public void onCreate(Bundle args) { arguments = args; start(); }

    private static void require(boolean condition) {
        if (!condition) throw new AssertionError("fixed assertion");
    }
    private boolean vpnDefault() {
        ConnectivityManager cm = (ConnectivityManager)getTargetContext().getSystemService(Context.CONNECTIVITY_SERVICE);
        Network n = cm.getActiveNetwork();
        NetworkCapabilities c = n == null ? null : cm.getNetworkCapabilities(n);
        return c != null && c.hasTransport(NetworkCapabilities.TRANSPORT_VPN);
    }
    private Socket dial() throws IOException {
        Socket raw = new Socket();
        try {
            raw.connect(new InetSocketAddress(InetAddress.getByAddress(TARGET), PORT), 5000);
            raw.setSoTimeout(8000);
            return raw;
        } catch (IOException e) { raw.close(); throw e; }
    }
    private void off() throws Exception {
        require(!vpnDefault());
        try (Socket ignored = dial()) { throw new AssertionError("unexpected direct path"); }
        catch (SocketTimeoutException | ConnectException | NoRouteToHostException allowed) { }
        // Other failures, including certificate failures, are not accepted as an off-control.
    }
    private static SSLContext trust(String encoded) throws Exception {
        require(encoded != null && encoded.length() <= 2048);
        byte[] cert = Base64.decode(encoded, Base64.NO_WRAP);
        KeyStore ks = KeyStore.getInstance(KeyStore.getDefaultType());
        ks.load(null, null);
        ks.setCertificateEntry("fixture-only", CertificateFactory.getInstance("X.509")
            .generateCertificate(new ByteArrayInputStream(cert)));
        TrustManagerFactory tm = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        tm.init(ks);
        SSLContext result = SSLContext.getInstance("TLS");
        result.init(null, tm.getTrustManagers(), null);
        return result;
    }
    private SSLSocket tls(Socket raw, SSLContext context, String hostname) throws IOException {
        SSLSocket secure = (SSLSocket)context.getSocketFactory().createSocket(raw, hostname, PORT, true);
        SSLParameters params = secure.getSSLParameters();
        params.setEndpointIdentificationAlgorithm("HTTPS");
        secure.setSSLParameters(params);
        require("HTTPS".equals(secure.getSSLParameters().getEndpointIdentificationAlgorithm()));
        try { secure.startHandshake(); return secure; }
        catch (IOException e) { secure.close(); throw e; }
    }
    private static byte[] body(String nonce) {
        require(nonce != null && nonce.matches("[0-9a-f]{64}"));
        byte[] out = new byte[SIZE]; Arrays.fill(out, (byte)'x');
        byte[] prefix = (nonce+":").getBytes(StandardCharsets.US_ASCII);
        System.arraycopy(prefix,0,out,0,prefix.length); return out;
    }
    private static byte[] readExact(InputStream in, int size) throws IOException {
        byte[] result = new byte[size];
        int pos=0;
        while(pos<size) { int got=in.read(result,pos,size-pos); if(got<0) throw new EOFException(); pos+=got; }
        return result;
    }
    private static String responseHeader(InputStream in) throws IOException {
        ByteArrayOutputStream b=new ByteArrayOutputStream();
        while(b.size()<4096) {
            int ch=in.read(); if(ch<0) throw new EOFException(); b.write(ch);
            String text=b.toString("US-ASCII");
            if(text.endsWith("\r\n\r\n")) return text;
        }
        throw new IOException("header bound");
    }
    private void positive(SSLContext valid, String nonce) throws Exception {
        require(vpnDefault());
        byte[] payload=body(nonce);
        try(Socket raw=dial(); SSLSocket tls=tls(raw,valid,HOST)) {
            OutputStream out=tls.getOutputStream();
            out.write(("POST /nonce HTTP/1.1\r\nHost: "+HOST+"\r\nContent-Length: "+SIZE+
                       "\r\nConnection: close\r\n\r\n").getBytes(StandardCharsets.US_ASCII));
            out.write(payload);out.flush();
            InputStream in=tls.getInputStream();
            require(responseHeader(in).equals("HTTP/1.1 200 OK\r\nContent-Length: "+SIZE+"\r\nConnection: close\r\n\r\n"));
            require(Arrays.equals(payload,readExact(in,SIZE)));
        }
    }
    private void negative(SSLContext cert, String hostname) throws Exception {
        require(vpnDefault());
        // The TCP connection itself must succeed. Only a TLS rejection qualifies.
        try(Socket raw=dial()) {
            try(SSLSocket ignored=tls(raw,cert,hostname)) { throw new AssertionError("invalid TLS accepted"); }
            catch(SSLHandshakeException | SSLPeerUnverifiedException rejected) { }
        }
    }

    // Bounded, exact accessible elements only. No coordinate taps or ancestor clicks.
    private List<AccessibilityNodeInfo> nodes(String pkg) {
        AccessibilityNodeInfo root=getUiAutomation().getRootInActiveWindow();
        if(root==null || root.getPackageName()==null || !pkg.contentEquals(root.getPackageName()))return Collections.emptyList();
        List<AccessibilityNodeInfo> found=new ArrayList<>();
        ArrayDeque<AccessibilityNodeInfo> queue=new ArrayDeque<>(); queue.add(root);
        while(!queue.isEmpty()) {
            if(found.size()+queue.size()>250)return Collections.emptyList();
            AccessibilityNodeInfo n=queue.remove();
            found.add(n);
            for(int i=0;i<n.getChildCount();i++) {
                AccessibilityNodeInfo c=n.getChild(i); if(c!=null)queue.add(c);
            }
        }
        return new ArrayList<>(new LinkedHashSet<>(found));
    }
    private static boolean exact(CharSequence v,String text) { return v!=null&&text.contentEquals(v); }
    private static boolean label(AccessibilityNodeInfo n,String text) {
        return exact(n.getText(),text)||exact(n.getContentDescription(),text)||exact(n.getHintText(),text);
    }
    private static boolean action(AccessibilityNodeInfo n,int id) {
        for(AccessibilityNodeInfo.AccessibilityAction a:n.getActionList())if(a.getId()==id)return true;
        return false;
    }
    private AccessibilityNodeInfo unique(String pkg,String text,boolean edit) {
        List<AccessibilityNodeInfo> matches=new ArrayList<>();
        for(AccessibilityNodeInfo n:nodes(pkg)) {
            if(exact(n.getPackageName(),pkg)&&n.isVisibleToUser()&&n.isEnabled()&&label(n,text) &&
                (edit ? n.isEditable()&&action(n,AccessibilityNodeInfo.ACTION_SET_TEXT) :
                        n.isClickable()&&action(n,AccessibilityNodeInfo.ACTION_CLICK))) matches.add(n);
        }
        return matches.size()==1 ? matches.get(0):null;
    }
    private boolean scroll(String pkg,int direction) {
        List<AccessibilityNodeInfo> options=new ArrayList<>();
        for(AccessibilityNodeInfo n:nodes(pkg))if(exact(n.getPackageName(),pkg)&&n.isVisibleToUser()&&n.isScrollable()&&
          exact(n.getClassName(),"android.widget.ScrollView")&&action(n,direction))options.add(n);
        return options.size()==1&&options.get(0).performAction(direction);
    }
    private void click(String pkg,String text,int direction) throws Exception {
        long deadline=SystemClock.elapsedRealtime()+18000;int scrolls=0;
        while(SystemClock.elapsedRealtime()<deadline) {
            AccessibilityNodeInfo n=unique(pkg,text,false);
            if(n!=null&&n.performAction(AccessibilityNodeInfo.ACTION_CLICK))return;
            if(direction!=0&&scrolls<5&&scroll(pkg,direction))scrolls++;
            Thread.sleep(300);
        }
        throw new AssertionError("required visible action unavailable");
    }
    private void field(String text,String value)throws Exception {
        long deadline=SystemClock.elapsedRealtime()+10000;
        while(SystemClock.elapsedRealtime()<deadline) {
            AccessibilityNodeInfo n=unique(APP,text,true);
            if(n!=null){
                Bundle args=new Bundle();args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,value);
                if(n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT,args))return;
            }
            Thread.sleep(300);
        }
        throw new AssertionError("required visible editable field unavailable");
    }
    private void clickConsent()throws Exception {
        String pkg="com.android.vpndialogs";
        long deadline=SystemClock.elapsedRealtime()+18000;
        while(SystemClock.elapsedRealtime()<deadline){
            boolean own=false;
            for(AccessibilityNodeInfo n:nodes(pkg)){
                if(!exact(n.getPackageName(),pkg)||!n.isVisibleToUser())continue;
                if("consent_dialog".equals(connectStage))connectStage="consent_owner";
                for(CharSequence v:new CharSequence[]{n.getText(),n.getContentDescription()})
                    if(v!=null&&v.toString().contains("IQ Tunnel"))own=true;
            }
            if(own&&!"consent_click".equals(connectStage))connectStage="consent_button";
            AccessibilityNodeInfo ok=own?unique(pkg,"OK",false):null;
            if(ok!=null){
                connectStage="consent_click";
                if(ok.performAction(AccessibilityNodeInfo.ACTION_CLICK))return;
            }
            Thread.sleep(300);
        }
        throw new AssertionError("owned VPN consent unavailable");
    }
    private void waitVpn(boolean expected)throws Exception {
        long deadline=SystemClock.elapsedRealtime()+20000;
        while(SystemClock.elapsedRealtime()<deadline) {
            if(vpnDefault()==expected)return;Thread.sleep(300);
        }
        throw new AssertionError("unexpected default network");
    }
    private void connect()throws Exception {
        connectStage="connect_precondition";
        require(!vpnDefault());
        int port=Integer.parseInt(arguments.getString("gateway_port",""));
        require(port>=1024&&port<=65535);
        connectStage="launch_app";
        Intent launch=getTargetContext().getPackageManager().getLaunchIntentForPackage(APP);
        require(launch!=null);launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);getTargetContext().startActivity(launch);
        connectStage="open_import";
        click(APP,"إضافة رابط أو اشتراك VPN",AccessibilityNodeInfo.ACTION_SCROLL_FORWARD);
        connectStage="edit_name";
        field("اسم السيرفر","IQT QA local only");
        connectStage="edit_payload";
        field("الصق رابط VPN أو رابط الاشتراك","socks://10.0.2.2:"+port);
        connectStage="save_profile";
        click(APP,"حفظ الرابط",0);
        connectStage="connect_button";
        click(APP,"اتصال بأول سيرفر محفوظ",AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD);
        // Normal Android VPN consent, exact visible system control. No direct grant.
        connectStage="consent_dialog";
        clickConsent();
        connectStage="vpn_default_wait";
        waitVpn(true);
    }
    private void stop()throws Exception {
        require(vpnDefault());
        click(APP,"إيقاف اتصال VPN",AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD);
        waitVpn(false);
    }
    private static final Pattern TOTAL=Pattern.compile("^تنزيل ([0-9]+(?:\\.[0-9]+)?) (B|KB|MB|GB) • رفع ([0-9]+(?:\\.[0-9]+)?) (B|KB|MB|GB)$");
    private static long total(String value,String unit) {
        int power=Arrays.asList("B","KB","MB","GB").indexOf(unit);
        require(power>=0);
        double result=Double.parseDouble(value)*Math.pow(1024,power);
        require(Double.isFinite(result)&&result>=0&&result<=9007199254740991L);
        return (long)result;
    }
    private void snapshot(Bundle result)throws Exception {
        require(vpnDefault());
        long deadline=SystemClock.elapsedRealtime()+12000;
        while(SystemClock.elapsedRealtime()<deadline){
            List<long[]> matches=new ArrayList<>();
            for(AccessibilityNodeInfo n:nodes(APP))if(exact(n.getPackageName(),APP)&&n.isVisibleToUser()){
                CharSequence value=n.getText()!=null?n.getText():n.getContentDescription();
                if(value==null)continue;
                Matcher m=TOTAL.matcher(value.toString());
                if(m.matches())matches.add(new long[]{total(m.group(1),m.group(2)),total(m.group(3),m.group(4))});
            }
            if(matches.size()==1){
                result.putString("dl",Long.toString(matches.get(0)[0]));
                result.putString("ul",Long.toString(matches.get(0)[1]));
                return;
            }
            Thread.sleep(300);
        }
        throw new AssertionError("counter snapshot unavailable");
    }
    @Override public void onStart(){
        Bundle result=new Bundle();String mode=arguments.getString("mode","");
        try{
            switch(mode){
                case "off":off();break;
                case "connect":connect();break;
                case "snapshot":snapshot(result);break;
                case "probe":
                    SSLContext valid=trust(arguments.getString("cert"));
                    positive(valid,arguments.getString("nonce"));
                    negative(valid,"wrong.invalid");
                    negative(trust(arguments.getString("wrong_cert")),HOST);
                    break;
                case "stop":stop();break;
                default:throw new AssertionError("unknown mode");
            }
            result.putString("receipt",mode+"=PASS");
            finish(Activity.RESULT_OK,result);
        }catch(Throwable failure){
            // Fixed stage/class only, never profile, address, payload or exception details.
            result.putString("receipt","FAIL");
            if("connect".equals(mode))result.putString("connect_stage",connectStage);
            finish(Activity.RESULT_CANCELED,result);
        }
    }
}
