#!/usr/bin/env bash
set -e

ROOT="CashCounterAndroid"
rm -rf "$ROOT"
mkdir -p \
  "$ROOT/.github/workflows" \
  "$ROOT/app/src/main/res/drawable" \
  "$ROOT/app/src/main/java/in/digintx/cashcounter" \
  "$ROOT/app/src/main/assets"

cat <<'EOF' > "$ROOT/settings.gradle"
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS); repositories { google(); mavenCentral() } }
rootProject.name = 'CashCounter'
include ':app'
EOF

cat <<'EOF' > "$ROOT/build.gradle"
plugins {
    id 'com.android.application' version '8.7.3' apply false
}
EOF

cat <<'EOF' > "$ROOT/gradle.properties"
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
EOF

cat <<'EOF' > "$ROOT/app/build.gradle"
plugins { id 'com.android.application' }

android {
    namespace 'in.digintx.cashcounter'
    compileSdk 35
    defaultConfig {
        applicationId 'in.digintx.cashcounter'
        minSdk 23
        targetSdk 35
        versionCode 1
        versionName '1.0'
    }
}
EOF

cat <<'EOF' > "$ROOT/app/src/main/AndroidManifest.xml"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <application
        android:allowBackup="true"
        android:icon="@drawable/ic_launcher"
        android:label="Cash Counter"
        android:supportsRtl="true"
        android:theme="@android:style/Theme.Material.Light.NoActionBar">

        <activity
            android:name=".MainActivity"
            android:configChanges="orientation|screenSize|keyboardHidden"
            android:exported="true"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

    </application>

</manifest>
EOF

cat <<'EOF' > "$ROOT/app/src/main/res/drawable/ic_launcher.xml"
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#173528"
        android:pathData="M24,8 H84 Q100,8 100,24 V84 Q100,100 84,100 H24 Q8,100 8,84 V24 Q8,8 24,8 Z" />
    <path
        android:fillColor="#E9F2EC"
        android:pathData="M30,36 H78 Q84,36 84,42 V66 Q84,72 78,72 H30 Q24,72 24,66 V42 Q24,36 30,36 Z" />
    <path
        android:fillColor="#176B45"
        android:pathData="M54,43 A11,11 0 1,0 54,65 A11,11 0 1,0 54,43 Z" />
</vector>
EOF

cat <<'EOF' > "$ROOT/app/src/main/java/in/digintx/cashcounter/MainActivity.java"
package in.digintx.cashcounter;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.print.PrintAttributes;
import android.print.PrintManager;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.LinearLayout;
import android.widget.Toast;

import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

public class MainActivity extends Activity {
    private static final int REQ_RESTORE_FILE = 1001;
    private static final int REQ_EXPORT_FILE = 1002;

    private WebView webView;
    private WebView printWebView;
    private ValueCallback<Uri[]> filePathCallback;
    private String pendingBackupJson;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        if (Build.VERSION.SDK_INT < 35) {
            getWindow().setStatusBarColor(Color.rgb(23, 53, 40));
            getWindow().setNavigationBarColor(Color.WHITE);
        }
        
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.WHITE);

        View statusBarBg = new View(this);
        statusBarBg.setBackgroundColor(Color.rgb(23, 53, 40));
        root.addView(statusBarBg, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0));

        webView = new WebView(this);
        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(true);
        settings.setAllowContentAccess(true);

        webView.setWebViewClient(new WebViewClient());
        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (filePathCallback != null) {
                    filePathCallback.onReceiveValue(null);
                }
                filePathCallback = callback;
                Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType("*/*");
                try {
                    startActivityForResult(
                            Intent.createChooser(intent, "Select backup JSON file"),
                            REQ_RESTORE_FILE
                    );
                } catch (Exception e) {
                    filePathCallback = null;
                    Toast.makeText(MainActivity.this, "No file picker found", Toast.LENGTH_SHORT).show();
                    return false;
                }
                return true;
            }
        });

        webView.addJavascriptInterface(new NativeBridge(this), "CashCounterNative");
        root.addView(webView, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        View navBarBg = new View(this);
        navBarBg.setBackgroundColor(Color.WHITE);
        root.addView(navBarBg, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0));

        root.setOnApplyWindowInsetsListener((v, insets) -> {
            int top;
            int bottom;
            int left;
            int right;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                Insets bars = insets.getInsets(
                        WindowInsets.Type.systemBars() | WindowInsets.Type.ime());
                top = bars.top;
                bottom = bars.bottom;
                left = bars.left;
                right = bars.right;
            } else {
                top = insets.getSystemWindowInsetTop();
                bottom = insets.getSystemWindowInsetBottom();
                left = insets.getSystemWindowInsetLeft();
                right = insets.getSystemWindowInsetRight();
            }

            ViewGroup.LayoutParams topLp = statusBarBg.getLayoutParams();
            if (topLp.height != top) {
                topLp.height = top;
                statusBarBg.setLayoutParams(topLp);
            }

            ViewGroup.LayoutParams botLp = navBarBg.getLayoutParams();
            if (botLp.height != bottom) {
                botLp.height = bottom;
                navBarBg.setLayoutParams(botLp);
            }

            root.setPadding(left, 0, right, 0);

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                return WindowInsets.CONSUMED;
            } else {
                return insets.consumeSystemWindowInsets();
            }
        });

                setContentView(root);

        root.post(() -> {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                WindowInsetsController wic =
                        root.getWindowInsetsController();

                if (wic != null) {
                    wic.setSystemBarsAppearance(
                            WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS,
                            WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                                    | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
                    );
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                getWindow().getDecorView().setSystemUiVisibility(
                        View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
                );
            }
        });

        webView.loadUrl("file:///android_asset/index.html");
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);

        if (requestCode == REQ_RESTORE_FILE) {
            if (filePathCallback != null) {
                Uri[] results = null;
                if (resultCode == Activity.RESULT_OK && data != null && data.getData() != null) {
                    results = new Uri[]{ data.getData() };
                }
                filePathCallback.onReceiveValue(results);
                filePathCallback = null;
            }
            return;
        }

        if (requestCode == REQ_EXPORT_FILE) {
            if (resultCode == Activity.RESULT_OK && data != null && data.getData() != null && pendingBackupJson != null) {
                Uri uri = data.getData();
                try (OutputStream os = getContentResolver().openOutputStream(uri)) {
                    if (os != null) {
                        os.write(pendingBackupJson.getBytes(StandardCharsets.UTF_8));
                        os.flush();
                        Toast.makeText(this, "Backup saved successfully", Toast.LENGTH_SHORT).show();
                    }
                } catch (Exception e) {
                    Toast.makeText(this, "Failed to save backup", Toast.LENGTH_SHORT).show();
                }
            }
            pendingBackupJson = null;
        }
    }

    @SuppressWarnings("deprecation")
    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
        } else {
            super.onBackPressed();
        }
    }

    public class NativeBridge {
        private final Context context;

        NativeBridge(Context c) {
            context = c;
        }

        @JavascriptInterface
        public void shareText(String text) {
            runOnUiThread(() -> {
                Intent send = new Intent(Intent.ACTION_SEND);
                send.setType("text/plain");
                send.putExtra(Intent.EXTRA_TEXT, text);
                startActivity(Intent.createChooser(send, "Share cash counting statement"));
            });
        }

        @JavascriptInterface
        public void printHtml(String html) {
            runOnUiThread(() -> {
                printWebView = new WebView(context);
                printWebView.setWebViewClient(new WebViewClient() {
                    @Override
                    public void onPageFinished(WebView view, String url) {
                        PrintManager pm = (PrintManager) getSystemService(Context.PRINT_SERVICE);
                        if (pm != null) {
                            String jobName = "Cash Counter Statement";
                            pm.print(jobName, view.createPrintDocumentAdapter(jobName),
                                    new PrintAttributes.Builder().build());
                        }
                    }
                });
                printWebView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null);
            });
        }

        @JavascriptInterface
        public void printPage() {
            runOnUiThread(() -> {
                PrintManager pm = (PrintManager) getSystemService(Context.PRINT_SERVICE);
                if (pm != null) {
                    String jobName = "Cash Counter Statement";
                    pm.print(jobName, webView.createPrintDocumentAdapter(jobName),
                            new PrintAttributes.Builder().build());
                }
            });
        }

        @JavascriptInterface
        public void exportBackup(String json) {
            runOnUiThread(() -> {
                pendingBackupJson = json;
                Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                intent.addCategory(Intent.CATEGORY_OPENABLE);
                intent.setType("application/json");
                intent.putExtra(Intent.EXTRA_TITLE, "cash-counter-backup.json");
                try {
                    startActivityForResult(intent, REQ_EXPORT_FILE);
                } catch (Exception e) {
                    pendingBackupJson = null;
                    Toast.makeText(context, "Unable to save file", Toast.LENGTH_SHORT).show();
                }
            });
        }
    }
}
EOF

cat <<'EOF' > "$ROOT/app/src/main/assets/index.html"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#173528">
<title>Cash Counter</title>
<style>
:root{--green:#176b45;--dark:#173528;--mint:#e1f2e8;--bg:#f4f7f4;--card:#fff;--muted:#718078;--line:#e3eae5;--danger:#b42318}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:#1d3027;font-family:system-ui,-apple-system,Segoe UI,Roboto,Arial,sans-serif;padding-bottom:90px}
header{background:var(--dark);color:white;padding:18px 18px 16px;position:sticky;top:0;z-index:5;box-shadow:0 2px 10px #0001}
.headrow{display:flex;align-items:center;justify-content:space-between;gap:12px}h1{font-size:24px;margin:0;font-weight:800;letter-spacing:-.5px}.sub{font-size:12px;color:#c7d8ce;margin-top:3px}
main{max-width:680px;margin:auto;padding:14px}.panel{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:14px;margin-bottom:12px;box-shadow:0 2px 8px #153d2910}
.sectiontitle{font-weight:800;margin:2px 0 12px;font-size:15px}
.denom{display:grid;grid-template-columns:72px 42px minmax(42px,1fr) 42px 76px;gap:7px;align-items:center;padding:8px 0;border-bottom:1px solid #edf1ee}.denom:last-child{border:0}
.denom-label{background:#eef3ef;border-radius:10px;padding:12px 4px;text-align:center;font-weight:800;font-size:15px}
.qty{width:100%;min-width:0;text-align:center;border:1px solid var(--line);border-radius:10px;padding:10px 2px;font-size:17px;font-weight:700;color:#263d30;background:#fff}
button{border:0;border-radius:11px;font-weight:750;cursor:pointer;font-size:16px;min-height:42px}
.step{background:#edf2ee;color:#365344}.plus{background:#dff1e6;color:#176b45}.minus{background:#edf1ee;color:#405449}.subtotal{text-align:right;font-variant-numeric:tabular-nums;color:#607267;font-size:14px}
input,textarea{width:100%;border:1px solid var(--line);border-radius:11px;padding:12px;font:inherit;background:white;color:#20372a;outline:none}
input:focus,textarea:focus{border-color:#62a982;box-shadow:0 0 0 3px #62a98220}
.fieldgrid{display:grid;grid-template-columns:1fr 1fr;gap:9px}.field label{font-size:12px;color:var(--muted);display:block;margin:0 0 5px 2px;font-weight:700}
.totalbar{background:var(--dark);color:white;border-radius:18px;padding:16px;display:flex;align-items:center;justify-content:space-between;gap:10px}
.total-label{font-size:12px;color:#c7d8ce;font-weight:800;letter-spacing:1px}.total-number{font-size:35px;font-weight:850;letter-spacing:-1px;margin:2px 0}.words{font-size:13px;color:#d2e1d8;line-height:1.4}
.primary{background:#167348;color:white;padding:12px 16px}.secondary{background:#edf3ef;color:#24523a;padding:11px 14px}.danger{background:#fff0ef;color:var(--danger);padding:9px 12px}.actions{display:flex;flex-wrap:wrap;gap:8px;margin-top:12px}.actions button{flex:1}
nav{position:fixed;bottom:0;left:0;right:0;background:#fff;border-top:1px solid var(--line);display:flex;justify-content:center;z-index:8;padding:7px 8px calc(7px + env(safe-area-inset-bottom))}
nav button{background:transparent;color:#75857b;flex:1;max-width:170px;min-height:54px;font-size:12px}
nav button.active{color:var(--green);background:#eef7f1}nav .ico{display:block;font-size:20px;line-height:22px;margin-bottom:3px}
.hidden{display:none!important}.record{padding:12px 0;border-bottom:1px solid var(--line)}.record:last-child{border:0}.recordtop{display:flex;justify-content:space-between;gap:10px}.recordname{font-weight:800}.recordmeta{font-size:12px;color:var(--muted);margin-top:3px}.recordamt{font-weight:850;color:var(--green);white-space:nowrap}
.empty{text-align:center;color:var(--muted);padding:30px 12px}.small{font-size:12px;color:var(--muted)}.toolbar{display:flex;gap:8px}.toolbar button{min-width:42px;background:#ffffff20;color:white}
#toast{position:fixed;bottom:82px;left:50%;transform:translateX(-50%);background:#172d22;color:white;padding:10px 16px;border-radius:20px;font-size:13px;z-index:20;display:none;max-width:90%;text-align:center}
@media(max-width:390px){.denom{grid-template-columns:62px 38px minmax(35px,1fr) 38px 65px;gap:5px}.denom-label{font-size:14px}.subtotal{font-size:12px}.fieldgrid{grid-template-columns:1fr}}
@media print{header,nav,.no-print,#history,#customers,#settings{display:none!important}body{background:white;padding:0}main{padding:0}.panel{box-shadow:none;border:0}.totalbar{background:#eee;color:#111}.words,.total-label{color:#333}}
</style>
</head>
<body>
<header><div class="headrow"><div><h1>Cash Counter</h1><div class="sub">Cash Counting &amp; Customer Records</div></div><div class="toolbar"><button title="Reset counter" onclick="resetCounter()">↻</button></div></div></header>
<main>
<section id="counter">
 <div class="panel">
  <div class="sectiontitle">Notes &amp; Coins</div>
  <div id="denominations"></div>
 </div>
 <div class="panel">
  <div class="sectiontitle">Customer Details <span class="small">(optional)</span></div>
  <div class="fieldgrid">
   <div class="field"><label for="customerName">Customer name</label><input id="customerName" placeholder="Enter name"></div>
   <div class="field"><label for="customerMobile">Mobile number</label><input id="customerMobile" inputmode="numeric" placeholder="Enter mobile"></div>
  </div>
  <div class="field" style="margin-top:9px"><label for="remarks">Remarks (optional)</label><textarea id="remarks" rows="2" placeholder="Add a note"></textarea></div>
 </div>
 <div class="totalbar">
  <div style="min-width:0"><div class="total-label">TOTAL AMOUNT</div><div class="total-number" id="total">₹0</div><div class="words" id="amountWords">Zero Rupees Only</div></div>
  <button class="primary no-print" onclick="saveRecord()">Save</button>
 </div>
 <div class="actions no-print">
  <button class="secondary" onclick="shareCurrent()">↗ Share</button>
  <button class="secondary" onclick="printCurrent()">▤ PDF / Print</button>
  <button class="secondary" onclick="clearFields()">Clear</button>
 </div>
</section>
<section id="history" class="hidden">
 <div class="panel">
  <div class="sectiontitle">Saved History</div>
  <input id="historySearch" placeholder="Search name or mobile" oninput="renderHistory()">
  <div id="historyList"></div>
 </div>
</section>
<section id="customers" class="hidden">
 <div class="panel">
  <div class="sectiontitle">Customers</div>
  <input id="customerSearch" placeholder="Search customer name or mobile" oninput="renderCustomers()">
  <div id="customerList"></div>
 </div>
</section>
<section id="settings" class="hidden">
 <div class="panel">
  <div class="sectiontitle">Settings &amp; Backup</div>
  <p class="small">Your records are stored locally on this device in this app. Export a backup regularly so you can restore it if you change or reset your phone.</p>
  <div class="actions">
   <button class="secondary" onclick="exportBackup()">Export Backup</button>
   <button class="secondary" onclick="document.getElementById('restoreFile').click()">Restore Backup</button>
   <input id="restoreFile" class="hidden" type="file" accept=".json,application/json" onchange="restoreBackup(event)">
  </div>
  <div class="actions"><button class="danger" onclick="deleteAll()">Delete All Records</button></div>
  <p class="small">Currency: Indian Rupee (INR). No login or internet connection is required for counting and saving.</p>
 </div>
</section>
</main>
<nav class="no-print">
 <button class="active" data-tab="counter" onclick="showTab('counter',this)"><span class="ico">▦</span>Counter</button>
 <button data-tab="history" onclick="showTab('history',this)"><span class="ico">▤</span>History</button>
 <button data-tab="customers" onclick="showTab('customers',this)"><span class="ico">♙</span>Customers</button>
 <button data-tab="settings" onclick="showTab('settings',this)"><span class="ico">⚙</span>Settings</button>
</nav>
<div id="toast"></div>
<script>
const denoms=[500,200,100,50,20,10,5,2,1];
let counts=Object.fromEntries(denoms.map(d=>[d,0]));
let records=loadRecords();
let toastTimer;
const fmt=n=>Number(n).toLocaleString('en-IN');
function loadRecords(){try{return JSON.parse(localStorage.getItem('cashCounterRecords')||'[]')}catch(e){return []}}
function persist(){localStorage.setItem('cashCounterRecords',JSON.stringify(records))}
function toast(s){const t=document.getElementById('toast');t.textContent=s;t.style.display='block';clearTimeout(toastTimer);toastTimer=setTimeout(()=>t.style.display='none',2300)}
function amount(){return denoms.reduce((s,d)=>s+d*counts[d],0)}
function wordsUnder1000(n){const a=['','One','Two','Three','Four','Five','Six','Seven','Eight','Nine','Ten','Eleven','Twelve','Thirteen','Fourteen','Fifteen','Sixteen','Seventeen','Eighteen','Nineteen'];const b=['','','Twenty','Thirty','Forty','Fifty','Sixty','Seventy','Eighty','Ninety'];if(n<20)return a[n];if(n<100)return b[Math.floor(n/10)]+(n%10?' '+a[n%10]:'');return a[Math.floor(n/100)]+' Hundred'+(n%100?' '+wordsUnder1000(n%100):'')}
function numberWords(n){if(n===0)return 'Zero Rupees Only';if(n>999999999)return 'Amount too large';let parts=[];const units=[[10000000,'Crore'],[100000,'Lakh'],[1000,'Thousand'],[1,'']];for(const [v,label] of units){if(n>=v){const q=Math.floor(n/v);n%=v;if(v===1)parts.push(wordsUnder1000(q));else parts.push(wordsUnder1000(q)+' '+label)}}return parts.join(' ')+' Rupees Only'}
function renderDenoms(){const root=document.getElementById('denominations');root.innerHTML='';denoms.forEach(d=>{const row=document.createElement('div');row.className='denom';row.innerHTML=`<div class="denom-label">₹${d}</div><button class="step minus" aria-label="Decrease ${d}" onclick="change(${d},-1)">−</button><input class="qty" type="number" min="0" step="1" inputmode="numeric" id="q${d}" value="${counts[d]}" aria-label="${d} quantity" onfocus="this.select()" oninput="setQty(${d},this.value,true)" onblur="update()"><button class="step plus" aria-label="Increase ${d}" onclick="change(${d},1)">+</button><div class="subtotal" id="s${d}">₹0</div>`;root.appendChild(row)})}
function update(fromInput){let t=amount();document.getElementById('total').textContent='₹'+fmt(t);document.getElementById('amountWords').textContent=numberWords(t);denoms.forEach(d=>{const q=document.getElementById('q'+d);if(q && (!fromInput || document.activeElement!==q)){if(Number(q.value)!==counts[d] || q.value==='')q.value=counts[d]}const s=document.getElementById('s'+d);if(s)s.textContent='₹'+fmt(d*counts[d])})}
function change(d,delta){counts[d]=Math.max(0,counts[d]+delta);update()}
function setQty(d,v,fromInput){counts[d]=Math.max(0,Math.floor(Number(v)||0));update(fromInput)}
function resetCounter(){if(confirm('Reset all note and coin quantities?')){denoms.forEach(d=>counts[d]=0);update();toast('Counter reset')}}
function clearFields(){denoms.forEach(d=>counts[d]=0);['customerName','customerMobile','remarks'].forEach(id=>document.getElementById(id).value='');update();toast('New counting started')}
function snapshot(){return {id:Date.now().toString(),date:new Date().toISOString(),name:document.getElementById('customerName').value.trim(),mobile:document.getElementById('customerMobile').value.trim(),remarks:document.getElementById('remarks').value.trim(),counts:{...counts},total:amount()}}
function saveRecord(){const r=snapshot();if(!r.total){toast('Please enter at least one note or coin');return}records.unshift(r);persist();toast('Record saved successfully')}
function showTab(tab,btn){['counter','history','customers','settings'].forEach(x=>document.getElementById(x).classList.toggle('hidden',x!==tab));document.querySelectorAll('nav button').forEach(b=>b.classList.toggle('active',b===btn));if(tab==='history')renderHistory();if(tab==='customers')renderCustomers()}
function recordText(r){let lines=['CASH COUNTING STATEMENT','Customer: '+(r.name||'Not provided'),'Mobile: '+(r.mobile||'Not provided'),'Date: '+new Date(r.date).toLocaleString('en-IN'),''];denoms.forEach(d=>{let q=Number((r.counts&&r.counts[d])||0);if(q)lines.push('₹'+d+' × '+q+' = ₹'+fmt(d*q))});lines.push('','TOTAL: ₹'+fmt(r.total),'Amount in words: '+numberWords(r.total));if(r.remarks)lines.push('Remarks: '+r.remarks);return lines.join('\n')}
async function shareText(txt){if(window.CashCounterNative && window.CashCounterNative.shareText){window.CashCounterNative.shareText(txt);return}if(navigator.share){try{await navigator.share({title:'Cash Counting Statement',text:txt})}catch(e){}}else{try{await navigator.clipboard.writeText(txt);toast('Details copied to clipboard')}catch(e){toast('Please use PDF / Print')}}}
function shareCurrent(){const r=snapshot();if(!r.total){toast('Enter an amount first');return}shareText(recordText(r))}
function shareRecord(id){const r=records.find(x=>x.id===id);if(r)shareText(recordText(r))}
function printCurrent(){const r=snapshot();if(!r.total){toast('Enter an amount first');return}printRecord(r)}
function printSaved(id){const r=records.find(x=>x.id===id);if(r)printRecord(r)}
function buildReceiptHtml(r){return `<!doctype html><html><head><meta charset="utf-8"><title>Cash Counting Statement</title><style>body{font:15px Arial,sans-serif;padding:24px;color:#222}h2{color:#173528;margin:0 0 12px}p{line-height:1.5;margin:6px 0}table{width:100%;border-collapse:collapse;margin:16px 0}td,th{padding:9px;border-bottom:1px solid #ddd;text-align:left}th{background:#f3f6f4}.num{text-align:right}.total{font-size:22px;font-weight:bold;margin-top:16px;color:#173528}</style></head><body><h2>Cash Counting Statement</h2><p><strong>Customer:</strong> ${escapeHtml(r.name||'Not provided')}<br><strong>Mobile:</strong> ${escapeHtml(r.mobile||'Not provided')}<br><strong>Date:</strong> ${new Date(r.date).toLocaleString('en-IN')}</p><table><tr><th>Denomination</th><th class="num">Quantity</th><th class="num">Subtotal</th></tr>${denoms.filter(d=>r.counts&&Number(r.counts[d])>0).map(d=>`<tr><td>₹${d}</td><td class="num">${Number(r.counts[d])}</td><td class="num">₹${fmt(d*Number(r.counts[d]))}</td></tr>`).join('')}</table><div class="total">Total: ₹${fmt(r.total)}</div><p>${numberWords(r.total)}</p>${r.remarks?`<p><strong>Remarks:</strong> ${escapeHtml(r.remarks)}</p>`:''}</body></html>`}
function printRecord(r){const html=buildReceiptHtml(r);if(window.CashCounterNative && window.CashCounterNative.printHtml){window.CashCounterNative.printHtml(html);return}const w=window.open('','_blank');if(!w){window.print();return}w.document.write(html);w.document.close();setTimeout(()=>w.print(),400)}
function escapeHtml(s){return String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
function renderHistory(){const q=(document.getElementById('historySearch').value||'').toLowerCase();const list=records.filter(r=>(r.name||'').toLowerCase().includes(q)||(r.mobile||'').includes(q));const root=document.getElementById('historyList');if(!list.length){root.innerHTML='<div class="empty">No saved records found.</div>';return}root.innerHTML=list.map(r=>`<div class="record"><div class="recordtop"><div><div class="recordname">${escapeHtml(r.name||'Unnamed customer')}</div><div class="recordmeta">${escapeHtml(r.mobile||'No mobile')} · ${new Date(r.date).toLocaleString('en-IN')}</div></div><div class="recordamt">₹${fmt(r.total)}</div></div><div class="actions"><button class="secondary" onclick="loadRecord('${r.id}')">Open</button><button class="secondary" onclick="shareRecord('${r.id}')">Share</button><button class="secondary" onclick="printSaved('${r.id}')">Print</button><button class="danger" onclick="removeRecord('${r.id}')">Delete</button></div></div>`).join('')}
function loadRecord(id){const r=records.find(x=>x.id===id);if(!r)return;denoms.forEach(d=>counts[d]=Number((r.counts&&r.counts[d])||0));document.getElementById('customerName').value=r.name||'';document.getElementById('customerMobile').value=r.mobile||'';document.getElementById('remarks').value=r.remarks||'';update();showTab('counter',document.querySelector('[data-tab=counter]'));toast('Record opened. Save to keep changes as a new record.')}
function removeRecord(id){if(confirm('Delete this saved record?')){records=records.filter(r=>r.id!==id);persist();renderHistory();renderCustomers();toast('Record deleted')}}
function renderCustomers(){const q=(document.getElementById('customerSearch').value||'').toLowerCase();const map=new Map();records.forEach(r=>{if(!r.name&&!r.mobile)return;const key=(r.name||'').toLowerCase()+'|'+(r.mobile||'');if(!map.has(key))map.set(key,{name:r.name,mobile:r.mobile,count:0,total:0,last:r.date});const c=map.get(key);c.count++;c.total+=r.total;if(r.date>c.last)c.last=r.date});const arr=[...map.values()].filter(c=>(c.name||'').toLowerCase().includes(q)||(c.mobile||'').includes(q));const root=document.getElementById('customerList');root.innerHTML=arr.length?arr.map(c=>`<div class="record"><div class="recordname">${escapeHtml(c.name||'Unnamed customer')}</div><div class="recordmeta">${escapeHtml(c.mobile||'No mobile')} · ${c.count} saved record(s)</div><div class="recordamt">Total counted: ₹${fmt(c.total)}</div></div>`).join(''):'<div class="empty">Customer list will appear after you save records with a name or mobile number.</div>'}
function exportBackup(){const json=JSON.stringify({app:'Cash Counter',version:1,records},null,2);if(window.CashCounterNative && window.CashCounterNative.exportBackup){window.CashCounterNative.exportBackup(json);return}const blob=new Blob([json],{type:'application/json'});const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download='cash-counter-backup.json';a.click();URL.revokeObjectURL(a.href)}
function restoreBackup(e){const f=e.target.files[0];if(!f)return;const reader=new FileReader();reader.onload=()=>{try{const data=JSON.parse(reader.result);if(!Array.isArray(data.records))throw Error();if(confirm('Replace current saved records with '+data.records.length+' backup records?')){records=data.records;persist();toast('Backup restored');renderHistory();renderCustomers()}}catch(err){toast('Invalid backup file')}e.target.value=''};reader.readAsText(f)}
function deleteAll(){if(confirm('Permanently delete all saved records? Export a backup first if needed.')){records=[];persist();renderHistory();renderCustomers();toast('All records deleted')}}
renderDenoms();update();
</script>
</body>
</html>
EOF

cat <<'EOF' > "$ROOT/.github/workflows/build.yml"
name: Build Debug APK

on:
  workflow_dispatch:
  push:
    branches: [ main, master ]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          java-version: '17'
          distribution: 'temurin'

      - name: Setup Gradle
        uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.9'

      - name: Build Debug APK
        run: gradle assembleDebug

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: CashCounter-APK
          path: app/build/outputs/apk/debug/app-debug.apk
EOF

rm -f CashCounterAndroid.zip
if command -v zip >/dev/null 2>&1; then
  zip -r CashCounterAndroid.zip "$ROOT"
elif command -v python3 >/dev/null 2>&1; then
  python3 -m zipfile -c CashCounterAndroid.zip "$ROOT"
else
  echo "Folder '$ROOT' created (no zip/python3 tool found to compress)."
fi

echo "Done! Check CashCounterAndroid/ and CashCounterAndroid.zip"
