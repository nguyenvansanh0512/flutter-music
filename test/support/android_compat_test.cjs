const fs=require('fs'),assert=require('assert/strict');
const read=p=>fs.readFileSync(p,'utf8');
const settings=read('android/settings.gradle'),root=read('android/build.gradle'),app=read('android/app/build.gradle'),props=read('android/gradle.properties');
const checks=[
 ['declarative Flutter loader',()=>settings.includes("id 'dev.flutter.flutter-plugin-loader' version '1.0.0'")],
 ['no removed imperative loader',()=>!settings.includes('app_plugin_loader.gradle')],
 ['plugin repositories',()=>['google()','mavenCentral()','gradlePluginPortal()'].every(s=>settings.includes(s))],
 ['namespace retained',()=>app.includes("namespace 'com.example.spotify'")],
 ['application ID retained',()=>app.includes("applicationId 'com.example.spotify'")],
 ['MainActivity retained',()=>read('android/app/src/main/kotlin/com/example/spotify/MainActivity.kt').includes('class MainActivity: FlutterActivity()')],
 ['no unused Firebase build plugin',()=>![settings,root,app].some(s=>/google-services|firebase/i.test(s))],
 ['Internet permission',()=>read('android/app/src/main/AndroidManifest.xml').includes('android.permission.INTERNET')],
 ['template AGP compatibility flags',()=>props.includes('android.newDsl=false')&&props.includes('android.builtInKotlin=false')],
 ['Java and Kotlin target 17',()=>app.includes('JavaVersion.VERSION_17')&&app.includes('JvmTarget.JVM_17')],
 ['SDK template Gradle',()=>read('android/gradle/wrapper/gradle-wrapper.properties').includes('gradle-9.3.1-all.zip')],
 ['public env only',()=>!/^\s*-\s*\.env\s*$/m.test(read('pubspec.yaml'))&&read('pubspec.yaml').includes('- .env.public')],
 ['cross-drive Kotlin cache workaround',()=>props.includes('kotlin.incremental=false')],
 ['file picker compiles against lifecycle minimum SDK',()=>root.includes("name == 'file_picker'")&&root.includes('android.compileSdk = 36')],
];
for(const [label,test]of checks){assert(test(),label);console.log('PASS '+label)}
console.log('TOTAL '+checks.length+' Android source checks passed; not an APK/runtime test.');
