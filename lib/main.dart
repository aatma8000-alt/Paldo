import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';

// Run `flutterfire configure` and uncomment the generated import below if desired.
// import 'firebase_options.dart';

const purple = Color(0xFF8B5CF6);
const bg = Color(0xFF10101B);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // `flutterfire configure` creates platform Firebase config. The native
  // google-services.json / GoogleService-Info.plist are also required.
  await Firebase.initializeApp();
  runApp(const PaldoApp());
}

class PaldoApp extends StatelessWidget {
  const PaldoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'PALDO',
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(seedColor: purple, brightness: Brightness.dark),
      useMaterial3: true,
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: const Color(0xFF242238),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
    ),
    home: const AuthGate(),
  );
}

final auth = FirebaseAuth.instance;
final db = FirebaseFirestore.instance;
final storage = FirebaseStorage.instance;

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: auth.authStateChanges(),
    builder: (_, s) => s.connectionState == ConnectionState.waiting
      ? const Center(child: CircularProgressIndicator())
      : s.data == null ? const LoginPage() : const HomeShell(),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(), password = TextEditingController(), phone = TextEditingController(), otp = TextEditingController();
  String? verificationId;
  bool busy = false;
  Future<void> work(Future<void> Function() action) async {
    setState(() => busy = true);
    try { await action(); } on FirebaseAuthException catch(e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? e.code)));
    } catch(e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally { if(mounted) setState(() => busy = false); }
  }
  Future<void> google() => work(() async {
    final account = await GoogleSignIn().signIn();
    if(account == null) return;
    final tokens = await account.authentication;
    final credential = GoogleAuthProvider.credential(accessToken: tokens.accessToken, idToken: tokens.idToken);
    await auth.signInWithCredential(credential);
    await ensureProfile();
  });
  Future<void> emailLogin(bool create) => work(() async {
    final e=email.text.trim(), p=password.text;
    if(create) { await auth.createUserWithEmailAndPassword(email:e,password:p); await ensureProfile(); }
    else { await auth.signInWithEmailAndPassword(email:e,password:p); await ensureProfile(); }
  });
  Future<void> sendOtp() async {
    await work(() async {
      await auth.verifyPhoneNumber(
        phoneNumber: phone.text.trim(),
        verificationCompleted: (credential) async { await auth.signInWithCredential(credential); await ensureProfile(); },
        verificationFailed: (e) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? e.code))); },
        codeSent: (id, _) { if(mounted) setState(() => verificationId=id); },
        codeAutoRetrievalTimeout: (id) => verificationId=id,
      );
    });
  }
  Future<void> verifyOtp() => work(() async {
    if(verificationId == null) return;
    await auth.signInWithCredential(PhoneAuthProvider.credential(verificationId: verificationId!, smsCode: otp.text.trim()));
    await ensureProfile();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 30), const Text('PALDO.', textAlign: TextAlign.center, style: TextStyle(fontSize:42,fontWeight:FontWeight.w900,color:purple,letterSpacing:2)),
        const Text('जिंदगी के असली पल, दुनिया के साथ.', textAlign: TextAlign.center),
        const SizedBox(height: 28),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText:'Email')),
        const SizedBox(height:10), TextField(controller: password, obscureText:true, decoration: const InputDecoration(labelText:'Password (कम से कम 6 अक्षर)')),
        const SizedBox(height:12),
        FilledButton(onPressed: busy ? null : () => emailLogin(false), child: const Text('Email से Login')),
        OutlinedButton(onPressed: busy ? null : () => emailLogin(true), child: const Text('नया Email Account बनाएं')),
        const Divider(height:30),
        OutlinedButton.icon(onPressed: busy ? null : google, icon: const Icon(Icons.g_mobiledata), label: const Text('Continue with Google')),
        const Divider(height:30),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText:'Mobile number (+91...)')),
        const SizedBox(height:8), OutlinedButton(onPressed: busy ? null : sendOtp, child: const Text('OTP भेजें')),
        if(verificationId != null) ...[
          const SizedBox(height:8), TextField(controller: otp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText:'OTP')),
          FilledButton(onPressed: busy ? null : verifyOtp, child: const Text('OTP Verify करें')),
        ],
        if(busy) const Padding(padding:EdgeInsets.all(12),child:Center(child:CircularProgressIndicator())),
        const SizedBox(height:16), const Text('जारी रखकर आप PALDO की Terms और Privacy Policy से सहमत होते हैं।', textAlign:TextAlign.center, style:TextStyle(fontSize:11,color:Colors.white54)),
      ],
    )))),
  );
}

Future<void> ensureProfile() async {
  final u=auth.currentUser; if(u==null) return;
  final ref=db.collection('users').doc(u.uid);
  if(!(await ref.get()).exists) {
    await ref.set({'uid':u.uid,'name':u.displayName ?? (u.email?.split('@').first ?? 'PALDO User'),'email':u.email,'photoUrl':u.photoURL,'createdAt':FieldValue.serverTimestamp(),'bio':'','followers':0,'following':0});
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override State<HomeShell> createState()=>_HomeShellState();
}
class _HomeShellState extends State<HomeShell> {
  int tab=0;
  final pages=const [FeedPage(), ChallengePage(), CreatePage(), ChatPage(), ProfilePage()];
  @override Widget build(BuildContext context)=>Scaffold(
    body: pages[tab],
    bottomNavigationBar: NavigationBar(
      selectedIndex:tab, onDestinationSelected:(v)=>setState(()=>tab=v),
      backgroundColor:const Color(0xFF191827), indicatorColor:purple.withOpacity(.25),
      destinations:const [
        NavigationDestination(icon:Icon(Icons.home_outlined),label:'Home'),
        NavigationDestination(icon:Icon(Icons.local_fire_department_outlined),label:'Challenge'),
        NavigationDestination(icon:Icon(Icons.add_circle_outline),label:'Create'),
        NavigationDestination(icon:Icon(Icons.chat_bubble_outline),label:'Chat'),
        NavigationDestination(icon:Icon(Icons.person_outline),label:'Profile'),
      ],
    ),
  );
}

class FeedPage extends StatelessWidget {
  const FeedPage({super.key});
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('PALDO.',style:TextStyle(fontWeight:FontWeight.w900,color:purple)),actions:[IconButton(onPressed:()=>auth.signOut(),icon:const Icon(Icons.logout))]),
    body:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
      stream:db.collection('posts').orderBy('createdAt',descending:true).limit(50).snapshots(),
      builder:(context,s){
        if(s.hasError) return Center(child:Text('Feed error: ${s.error}'));
        if(!s.hasData) return const Center(child:CircularProgressIndicator());
        if(s.data!.docs.isEmpty) return const EmptyState(title:'अभी कोई पल नहीं है',sub:'पहला पल शेयर करके शुरुआत करो।');
        return ListView(children:[
          const Padding(padding:EdgeInsets.fromLTRB(16,12,16,8),child:Text('आज के पल ✨',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold))),
          const StoryStrip(),
          ...s.data!.docs.map((d)=>PostCard(id:d.id,data:d.data())),
        ]);
      },
    ),
  );
}

class StoryStrip extends StatelessWidget {
  const StoryStrip({super.key});
  @override Widget build(BuildContext context)=>SizedBox(height:100,child:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
    stream:db.collection('stories').where('expiresAt',isGreaterThan:Timestamp.now()).orderBy('expiresAt').limit(25).snapshots(),
    builder:(c,s)=>ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:12),children:[
      GestureDetector(onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const CreatePage(story:true))),child:const Padding(padding:EdgeInsets.all(8),child:Column(children:[CircleAvatar(radius:27,backgroundColor:purple,child:Icon(Icons.add)),Text('Your Pal')] ))),
      if(s.hasData) ...s.data!.docs.map((d)=>Padding(padding:const EdgeInsets.all(8),child:Column(children:[CircleAvatar(radius:27,backgroundImage:d.data()['mediaUrl']!=null?NetworkImage(d.data()['mediaUrl']):null,child:d.data()['mediaUrl']==null?const Icon(Icons.person):null),SizedBox(width:65,child:Text(d.data()['name']??'Pal',maxLines:1,overflow:TextOverflow.ellipsis))])))
    ]),
  ));
}

class PostCard extends StatelessWidget {
  final String id; final Map<String,dynamic> data;
  const PostCard({super.key,required this.id,required this.data});
  Future<void> react() async {
    final uid=auth.currentUser!.uid; final ref=db.collection('posts').doc(id);
    await db.runTransaction((t) async {
      final snap=await t.get(ref); final likes=List<String>.from(snap.data()?['likes']??[]);
      if(likes.contains(uid)){likes.remove(uid);}else{likes.add(uid);}
      t.update(ref,{'likes':likes,'likeCount':likes.length});
    });
  }
  @override Widget build(BuildContext context){
    final liked=List<String>.from(data['likes']??[]).contains(auth.currentUser?.uid);
    return Card(color:const Color(0xFF1B1A29),margin:const EdgeInsets.fromLTRB(12,8,12,10),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[const CircleAvatar(child:Icon(Icons.person)),const SizedBox(width:10),Expanded(child:Text(data['name']??'PALDO User',style:const TextStyle(fontWeight:FontWeight.bold))),const Icon(Icons.more_horiz)]),
      if((data['text']??'').toString().isNotEmpty) Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(data['text'],style:const TextStyle(fontSize:16))),
      if(data['mediaUrl']!=null) Padding(padding:const EdgeInsets.only(bottom:10),child:ClipRRect(borderRadius:BorderRadius.circular(12),child:Image.network(data['mediaUrl'],width:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const SizedBox(height:120,child:Center(child:Text('Media unavailable')))))),
      Row(children:[
        IconButton(onPressed:react,icon:Icon(liked?Icons.favorite:Icons.favorite_border,color:liked?Colors.pink: null)),
        Text('${data['likeCount']??0}'),
        IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CommentsPage(postId:id))),icon:const Icon(Icons.mode_comment_outlined)),
        Text('${data['commentCount']??0}'),
        const Spacer(),IconButton(onPressed:()=>ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Share feature अगली iteration में जोड़ा जाएगा।'))),icon:const Icon(Icons.share_outlined)),
      ]),
    ])));
  }
}

class CreatePage extends StatefulWidget {
  final bool story;
  const CreatePage({super.key,this.story=false});
  @override State<CreatePage> createState()=>_CreatePageState();
}
class _CreatePageState extends State<CreatePage>{
  final text=TextEditingController(); XFile? media; bool busy=false;
  Future<void> pick() async {final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:80);if(x!=null)setState(()=>media=x);}
  Future<void> publish() async {
    if(text.text.trim().isEmpty && media==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('कुछ लिखें या फोटो चुनें')));return;}
    setState(()=>busy=true);
    try{
      String? url;
      if(media!=null){final path='${widget.story?'stories':'posts'}/${auth.currentUser!.uid}/${DateTime.now().millisecondsSinceEpoch}_${media!.name}';final task=await storage.ref(path).putFile(File(media!.path));url=await task.ref.getDownloadURL();}
      final u=auth.currentUser!;
      final profile=await db.collection('users').doc(u.uid).get();
      final payload={'uid':u.uid,'name':profile.data()?['name']??u.displayName??'PALDO User','text':text.text.trim(),'mediaUrl':url,'createdAt':FieldValue.serverTimestamp()};
      if(widget.story){payload['expiresAt']=Timestamp.fromDate(DateTime.now().add(const Duration(hours:24)));await db.collection('stories').add(payload);}
      else{payload.addAll({'likes':<String>[],'likeCount':0,'commentCount':0,'visibility':'public'});await db.collection('posts').add(payload);}
      if(mounted){text.clear();setState(()=>media=null);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('आपका पल शेयर हो गया!')));Navigator.of(context).maybePop();}
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Upload failed: $e')));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.story?'Add Story':'अपना पल शेयर करो')),body:Padding(padding:const EdgeInsets.all(16),child:Column(children:[
    TextField(controller:text,maxLines:5,decoration:const InputDecoration(hintText:'आज का आपका पल क्या है? / Share your moment...')),
    const SizedBox(height:12),if(media!=null)Text('Selected: ${media!.name}'),
    OutlinedButton.icon(onPressed:pick,icon:const Icon(Icons.photo),label:const Text('Gallery से फोटो चुनें')),
    const Spacer(),SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:publish,child:busy?const CircularProgressIndicator():const Text('Publish'))),
  ])));
}

class ChallengePage extends StatelessWidget {
  const ChallengePage({super.key});
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Daily Challenge 🔥')),body:StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
    stream:db.collection('config').doc('dailyChallenge').snapshots(),
    builder:(c,s){final title=s.data?.data()?['title']??'आज अपनी सबसे बड़ी खुशी बताओ ❤️';final desc=s.data?.data()?['description']??'फोटो, वीडियो या टेक्स्ट के जरिए जवाब दो।';return Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(borderRadius:BorderRadius.circular(22),gradient:const LinearGradient(colors:[Color(0xFF6D28D9),Color(0xFF312E81)])),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('TODAY’S PALDO CHALLENGE'),const SizedBox(height:12),Text(title,style:const TextStyle(fontSize:26,fontWeight:FontWeight.bold)),const SizedBox(height:8),Text(desc),const SizedBox(height:18),FilledButton(onPressed:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>const CreatePage())),child:const Text('Challenge में हिस्सा लो'))])),
      const SizedBox(height:20),const Text('नियम',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const Text('• सम्मानजनक कंटेंट पोस्ट करें।\\n• अपना असली जवाब दें।\\n• दूसरों के जवाबों पर सकारात्मक प्रतिक्रिया दें।'),
    ]));},
  ));
}

class CommentsPage extends StatefulWidget {final String postId;const CommentsPage({super.key,required this.postId});@override State<CommentsPage> createState()=>_CommentsPageState();}
class _CommentsPageState extends State<CommentsPage>{
 final c=TextEditingController();
 Future<void> send() async {if(c.text.trim().isEmpty)return;final u=auth.currentUser!;final p=await db.collection('users').doc(u.uid).get();await db.collection('posts').doc(widget.postId).collection('comments').add({'uid':u.uid,'name':p.data()?['name']??'PALDO User','text':c.text.trim(),'createdAt':FieldValue.serverTimestamp()});await db.collection('posts').doc(widget.postId).update({'commentCount':FieldValue.increment(1)});c.clear();}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Comments')),body:Column(children:[
 Expanded(child:StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream:db.collection('posts').doc(widget.postId).collection('comments').orderBy('createdAt').snapshots(),builder:(c,s)=>ListView(children:(s.data?.docs??[]).map((d)=>ListTile(title:Text(d.data()['name']??'Pal'),subtitle:Text(d.data()['text']??''))).toList()))),
 SafeArea(child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[Expanded(child:TextField(controller:c,decoration:const InputDecoration(hintText:'Comment...'))),IconButton(onPressed:send,icon:const Icon(Icons.send,color:purple))])))
 ]));
}

class ProfilePage extends StatelessWidget {
 const ProfilePage({super.key});
 @override Widget build(BuildContext context){final u=auth.currentUser!;return Scaffold(appBar:AppBar(title:const Text('My Profile'),actions:[IconButton(onPressed:()=>auth.signOut(),icon:const Icon(Icons.logout))]),body:FutureBuilder<DocumentSnapshot<Map<String,dynamic>>>(future:db.collection('users').doc(u.uid).get(),builder:(c,s){final d=s.data?.data()??{};return Padding(padding:const EdgeInsets.all(20),child:Column(children:[CircleAvatar(radius:42,backgroundImage:d['photoUrl']!=null?NetworkImage(d['photoUrl']):null,child:d['photoUrl']==null?const Icon(Icons.person,size:42):null),const SizedBox(height:12),Text(d['name']??u.email??'PALDO User',style:const TextStyle(fontSize:22,fontWeight:FontWeight.bold)),Text(d['bio']??'PALDO पर अपना परिचय लिखें'),const SizedBox(height:18),Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[Text('${d['followers']??0}\\nFollowers',textAlign:TextAlign.center),Text('${d['following']??0}\\nFollowing',textAlign:TextAlign.center)]),const SizedBox(height:20),const Text('आपके पोस्ट Home Feed में दिखेंगे।') ]));}));
 }
}

class ChatPage extends StatelessWidget {
 const ChatPage({super.key});
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('PALDO Chat')),body:const EmptyState(title:'Chat जल्द आ रहा है',sub:'MVP के अगले चरण में one-to-one chat और message requests जोड़े जाएंगे।'));
}
class EmptyState extends StatelessWidget {
 final String title,sub;const EmptyState({super.key,required this.title,required this.sub});
 @override Widget build(BuildContext context)=>Center(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.auto_awesome,color:purple,size:48),const SizedBox(height:12),Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),const SizedBox(height:6),Text(sub,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white60))])));
}
