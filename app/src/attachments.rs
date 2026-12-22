use super::*;
use std::{path::{Path,PathBuf},ffi::OsString,os::windows::ffi::OsStringExt};
// Win32 OPENFILENAMEW. The dialog borrows the UTF-16 buffer only during the call.
#[repr(C)]
struct OpenFile {
 size:u32,owner:isize,instance:isize,filter:*const u16,custom:*mut u16,custom_size:u32,index:u32,file:*mut u16,capacity:u32,title_buffer:*mut u16,title_len:u32,folder:*const u16,title:*const u16,flags:u32,offset:u16,extension:u16,default_extension:*const u16,data:isize,hook:usize,template:*const u16,reserved:usize,reserved_len:u32,extended:u32,
}
#[link(name="comdlg32")]
extern "system" {fn GetOpenFileNameW(info:*mut OpenFile)->i32;fn CommDlgExtendedError()->u32;}
#[link(name="user32")]
extern "system" {fn GetActiveWindow()->isize;fn OpenClipboard(owner:isize)->i32;fn CloseClipboard()->i32;fn IsClipboardFormatAvailable(kind:u32)->i32;fn GetClipboardData(kind:u32)->isize;}
#[link(name="kernel32")]
extern "system" {fn GlobalLock(h:isize)->*const u8;fn GlobalUnlock(h:isize)->i32;fn GlobalSize(h:isize)->usize;fn GetDriveTypeW(root:*const u16)->u32;}
type Outcome=Result<Option<PathBuf>,&'static str>;
fn choose()->Outcome{
 let mut buf=vec![0u16;32768];
 unsafe{
 let mut dialog:OpenFile=std::mem::zeroed();dialog.size=std::mem::size_of::<OpenFile>() as u32;dialog.owner=GetActiveWindow();dialog.file=buf.as_mut_ptr();dialog.capacity=buf.len() as u32;
 // Existing files only; don't change cwd, dereference shortcuts or add to Recent.
 dialog.flags=0x1000|0x800|8|0x100000|0x2000000|0x80000;
 if GetOpenFileNameW(&mut dialog)==0{return if CommDlgExtendedError()==0{Ok(None)}else{Err("文件选择失败，请重新选择")}}
 let n=buf.iter().position(|&b|b==0).ok_or("文件路径过长")?;
 if n<3||buf[1]!=58||buf[2]!=92||!matches!(GetDriveTypeW([buf[0],58,92,0].as_ptr()),2|3|6){return Err("请选择本机磁盘上的文件")}
 Ok(Some(OsString::from_wide(&buf[..n]).into()))
 }
}
fn read_dib(explicit:bool)->Result<Option<Vec<u8>>,&'static str>{
 // CF_DIB belongs to the clipboard. Never retain a pointer after unlocking.
 unsafe{
 if !explicit&&IsClipboardFormatAvailable(13)!=0{return Ok(None)}
 if IsClipboardFormatAvailable(8)==0{return if explicit{Err("剪贴板里没有位图，请先复制图片")}else{Ok(None)}}
 if OpenClipboard(GetActiveWindow())==0{return Err("剪贴板忙，请重试")}
 let h=GetClipboardData(8);let len=if h!=0{GlobalSize(h)}else{0};
 let result=if !(40..=67108864).contains(&len){Err("图片无效或超过 64 MiB")}else{
 let ptr=GlobalLock(h);if ptr.is_null(){Err("无法读取图片")}else{let buf=std::slice::from_raw_parts(ptr,len).to_vec();GlobalUnlock(h);Ok(Some(buf))}};
 CloseClipboard();result
 }
}
fn paste(root:&Path,explicit:bool)->Outcome{
 let Some(bytes)=read_dib(explicit)? else{return Ok(None)};
 let field=|i:usize|u32::from_le_bytes(bytes[i..i+4].try_into().unwrap());
 let (header,w,raw_h,bpp,compression)=(field(0) as usize,field(4) as usize,field(8) as i32,(field(12)>>16) as usize,field(16));let h=raw_h.unsigned_abs() as usize;
 if !matches!(header,40|52|56|108|124)||!matches!(bpp,24|32)||!(compression==0||compression==3&&bpp==32)||w==0||h==0||w>16384||h>16384||w*h>16000000{return Err("仅支持 1600 万像素以内的 24/32 位位图")}
 let start=header+if compression==3&&header==40{12}else{0}+field(32) as usize*4;
 let stride=(w*bpp).div_ceil(32)*4;if start+stride*h>bytes.len(){return Err("位图不完整，请重新复制")}
 let mut rgba=Vec::with_capacity(w*h*4);
 for y in 0..h{let row=start+if raw_h>0{h-1-y}else{y}*stride;for x in 0..w{let i=row+x*(bpp/8);rgba.extend_from_slice(&[bytes[i+2],bytes[i+1],bytes[i],255]);}}
 let dir=root.join("images");std::fs::create_dir_all(&dir).map_err(|_|"无法创建图片目录")?;let path=dir.join(format!("粘贴-{}.png",chrono::Local::now().format("%Y%m%d-%H%M%S-%f")));
 offscreen::write_png(&path,w as u32,h as u32,&rgba).map_err(|_|"无法保存图片，请检查磁盘空间")?;Ok(Some(path))
}
impl TodayApp {
 pub(super) fn attachments(&mut self,ui:&mut Ui,focused:bool){
 // egui-winit consumes Ctrl+V keydown for text, but forwards keyup.
 let shortcut=focused&&ui.input(|i|i.focused&&i.modifiers.ctrl&&i.key_released(Key::V));
 let pick=Self::icon_button(ui,"＋","选择本地文件 · 仅记录路径").clicked();
 let explicit=ui.button("粘贴图片").on_hover_text("复制位图后按 Ctrl+V，或点此粘贴").clicked();
 if !self.store.root.as_os_str().is_empty()&&(pick||explicit||shortcut){
 let result=if pick{choose()}else{paste(&self.store.root,explicit)};
 match result{Ok(Some(p))=>{self.db.edit().attachment=Some(p);self.focus_draft=true;self.store.dirty()},Err(reason)=>self.tell(reason),_=>{}}
 }
 if let Some(p)=&self.db.current().attachment{
 let width=(ui.available_width()-91.).max(36.);let name=p.file_name().unwrap_or_default().to_string_lossy();
 ui.allocate_ui(vec2(width,32.),|ui|{ui.add(Label::new(muted(name)).truncate()).on_hover_text(p.display().to_string());});
 if Self::icon_button(ui,"×","移除附件引用，不删除本地文件").clicked(){self.db.edit().attachment=None;self.store.dirty();}
 }
 }
}
