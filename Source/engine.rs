use std::{env,fs,io::{self,Read,Write},time::{SystemTime,UNIX_EPOCH},os::unix::fs::DirBuilderExt};
fn main()->io::Result<()> {
    let dir=std::path::PathBuf::from(env::var_os("HOME").unwrap()).join("Library/Application Support/Better Notifs/Inbox");
    fs::DirBuilder::new().recursive(true).mode(0o700).create(&dir)?;
    let arg=env::args().nth(1).unwrap_or_default();
    let mut input=io::stdin().lock();
    let browser=arg.starts_with("chrome-extension://jicphoggmiapgmhnehlhiddjllfomecn/");
    let bytes=if browser {
        let mut size=[0;4]; input.read_exact(&mut size)?;
        let n=u32::from_le_bytes(size) as usize;
        if n>16384{return Ok(())}
        let mut body=vec![0;n]; input.read_exact(&mut body)?;body
    } else {
        if !matches!(arg.as_str(),"finished"|"question"|"permission"|"working"|"idle"|"failed"){return Ok(())}
        // Keep only the UUID needed to match a turn to local retry events.
        let mut prefix=Vec::new();
        (&mut input).take(4096).read_to_end(&mut prefix)?;
        io::copy(&mut input,&mut io::sink())?;
        let text=String::from_utf8_lossy(&prefix);
        let session=text.split_once("\"session_id\"").and_then(|(_,v)|v.trim_start().strip_prefix(':'))
            .and_then(|v|v.trim_start().strip_prefix('"')).and_then(|v|v.split_once('"')).map(|(id,_)|id)
            .filter(|id|id.len()==36 && id.bytes().all(|b|b.is_ascii_hexdigit() || b==b'-')).unwrap_or("");
        format!(r#"{{"kind":"{}","session":"{}"}}"#,arg,session).into_bytes()
    };
    if browser {
        if let Some(key)=std::str::from_utf8(&bytes).ok().and_then(|v|v.strip_prefix("\"controls-")).and_then(|v|v.strip_suffix('"')){
            drop(input);
            return controls(key)
        }
    }
    if browser && bytes.windows(9).any(|s|s==b"\"youtube\"") {
        let age=fs::metadata(dir.parent().unwrap().join("media-active")).and_then(|m|m.modified()).ok().and_then(|t|t.elapsed().ok());
        if !age.is_some_and(|d|d.as_secs()<15){io::stdout().write_all(b"\x02\0\0\0{}")?;return Ok(())}
    }
    extern "C" {fn getppid()->i32;}
    let id=format!("{}-{}-{}",SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_nanos(),std::process::id(),unsafe{getppid()});
    let tmp=dir.join(format!("{id}.tmp"));
    fs::write(&tmp,bytes)?;fs::rename(tmp,dir.join(format!("{id}.json")))?;
    if browser {io::stdout().write_all(b"\x02\0\0\0{}")?}
    Ok(())
}
// 0 hidden, 1 player, 2 finished, 3 question, 4 permission, 9 Claude Code failure
#[derive(Default)]
struct State {alert:i32,until:f64,last:[f64;10],busy:bool,quiet:f64}
impl State {
 fn step(&mut self, now:f64,event:i32,duration:f64,show:bool)->i32{
    let mut e=event;
    match event {
      5=>{self.busy=true;self.quiet=0.;},
      6|8 if self.busy=>{if self.quiet==0.{self.quiet=now}
        if now-self.quiet>=0.85{self.busy=false;e=if event==8{3}else{2}}},
      7=>{self.busy=false;self.quiet=0.},
      _=>()
    }
    if matches!(e,2..=4|9) && (self.last[e as usize]==0. || now-self.last[e as usize]>1.5){
        self.last[e as usize]=now;self.alert=e;self.until=now+duration;
    }
    if now<self.until {self.alert} else {show as i32}
 }
}
use std::sync::Mutex;
static STATE:Mutex<Option<State>>=Mutex::new(None);
#[no_mangle]
pub extern "C" fn drop_step(now:f64,event:i32,duration:f64,show:i32)->i32{
 STATE.lock().unwrap().get_or_insert_with(State::default).step(now,event,duration,show!=0)
}
#[test]fn takeover(){let mut s=State::default();for (t,e,m,r) in [(1.,0,true,1),(2.,2,true,2),(3.,2,true,2),(5.1,0,true,1),(6.,3,false,3),(7.,4,true,4),(11.,0,false,0)]{assert_eq!(s.step(t,e,3.,m),r)}}
#[test]fn transient_stop(){let mut s=State::default();for (t,e,r) in [(1.,5,0),(2.,6,0),(2.6,5,0),(3.,6,0),(4.,6,2),(9.,6,0),(10.,5,0),(11.,7,0),(12.,6,0)]{assert_eq!(s.step(t,e,3.,false),r)}}

use std::sync::atomic::{AtomicU32,Ordering};
static LEVEL:AtomicU32=AtomicU32::new(0);
#[no_mangle]
pub unsafe extern "C" fn bn_samples(ptr:*const f32,n:usize){
 if ptr.is_null() || n==0 {return}
 let x=std::slice::from_raw_parts(ptr,n);
 let rms=(x.iter().map(|v|v*v).sum::<f32>()/(n as f32)).sqrt();
 if rms.is_finite(){LEVEL.fetch_max(rms.clamp(0.,1.).to_bits(),Ordering::Relaxed);}
}
#[no_mangle]
pub extern "C" fn bn_level()->f32{f32::from_bits(LEVEL.swap(0,Ordering::Relaxed))}
#[test]fn audio_meter(){
 let x=[0.25f32,-0.25,0.25,-0.25];
 unsafe{bn_samples(x.as_ptr(),x.len())}
 assert_eq!(bn_level(),0.25);assert_eq!(bn_level(),0.);
}
use std::os::unix::net::UnixDatagram;
fn channel_path(key:&str)->Option<std::path::PathBuf>{
    if key.len()!=16 || !key.bytes().all(|b|b.is_ascii_hexdigit()){return None}
    Some(std::path::PathBuf::from(env::var_os("HOME")?).join("Library/Application Support/Better Notifs/Inbox").join(key))
}
// Only the selected tab gets the command. No network listener or tab permissions.
#[no_mangle]
pub unsafe extern "C" fn bn_control(key:*const std::os::raw::c_char,action:u8)->bool{
    if key.is_null() || action>2{return false}
    let Some(path)=std::ffi::CStr::from_ptr(key).to_str().ok().and_then(channel_path) else{return false};
    UnixDatagram::unbound().and_then(|s|{s.set_nonblocking(true)?;s.send_to(&[action],path)}).is_ok()
}
fn controls(key:&str)->io::Result<()>{
    let Some(path)=channel_path(key) else{return Ok(())};
    let socket=UnixDatagram::bind(&path)?;
    // Chromium closes stdin when the content script disconnects.
    let reader=socket.try_clone()?;
    std::thread::spawn(move || {
        let mut out=io::stdout().lock();
        let mut buf=[0;2];
        while let Ok(n)=reader.recv(&mut buf){
            if n!=1 || buf[0]>2{continue}
            if out.write_all(&[1,0,0,0,b'0'+buf[0]]).and_then(|_|out.flush()).is_err(){break}
        }
    });
    let _=io::copy(&mut io::stdin().lock(),&mut io::sink());
    let _=fs::remove_file(path);
    Ok(())
}

#[test]fn failed_turn(){
 let mut s=State::default();
 assert_eq!(s.step(1.,9,3.8,true),9);
 assert_eq!(s.step(2.,0,3.8,true),9);
 assert_eq!(s.step(5.,0,3.8,true),1);
}
