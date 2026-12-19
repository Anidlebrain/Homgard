using System;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Linq;
using System.Drawing;
using System.Threading.Tasks;
using System.Diagnostics;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using Microsoft.Win32;
using System.Windows.Forms;

static class Patch {
    internal const string PckHash="CF510621C0B88520663C75FD208FF6E1B2D40B333A323492C4FBD80FB5ADDF54";
    internal const string ExeHash="0F3AFA1809C8EC50F48FD261AADA47AB63D4C7907916CBA1BDA658C1BBF9137B";
    internal const long Size=2337837523L;
    internal static readonly string Root=AppDomain.CurrentDomain.BaseDirectory;
    internal static readonly string Data=Path.Combine(Root,"Homgard-ZH-Data");
    static string Cache=Path.Combine(Data,"Homgard-26991761-v1.2.pck");
    static string Config=Path.Combine(Data,"game.txt");
    static string Stamp=Path.Combine(Data,"ready.txt");
    static string Exe(string dir){return Path.Combine(dir,"Homgard.exe");}
    static string Pack(string dir){return Path.Combine(dir,"Homgard.pck");}
    static string Hash(string path){
        using(var h=SHA256.Create())
        using(var s=File.OpenRead(path)) return BitConverter.ToString(h.ComputeHash(s)).Replace("-","");
    }
    static string State(string path){
        FileInfo f=new FileInfo(path);
        return f.Length+" "+f.LastWriteTimeUtc.Ticks;
    }
    static string Fingerprint(string dir,string output){
        return PckHash+"\n"+dir+"\n"+State(Exe(dir))+"\n"+State(Pack(dir))+"\n"+State(output)+"\n"+Assembly.GetExecutingAssembly().ManifestModule.ModuleVersionId;
    }
    internal static bool Exists(string dir) {
        try {return !String.IsNullOrWhiteSpace(dir)&&File.Exists(Exe(dir))&&File.Exists(Pack(dir));}
        catch {return false;}
    }
    internal static string Find(){
        try{if(File.Exists(Config)){
            string last=File.ReadAllText(Config).Trim();
            if(Exists(last))return last;
        }}catch{}
        var roots=new List<string>();
        try{roots.Add(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam","SteamPath","") as string);}catch{}
        try{roots.Add(Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Valve\Steam","InstallPath","") as string);}catch{}
        roots.Add(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),"Steam"));
        foreach(string home in roots.ToArray()){
            if(String.IsNullOrEmpty(home))continue;
            try {
                string vdf=Path.Combine(home,"steamapps","libraryfolders.vdf");
                if(File.Exists(vdf))foreach(string line in File.ReadLines(vdf)){
                    var m=Regex.Match(line,"^\\s*\"path\"\\s*\"([^\"]+)\"");
                    if(m.Success)roots.Add(m.Groups[1].Value.Replace(@"\\",@"\"));
                }
            }catch{}
        }
        foreach(string home in roots){
            if(String.IsNullOrEmpty(home))continue;
            try{
                string g=Path.Combine(home,"steamapps","common","Homgard");
                if(Exists(g))return Path.GetFullPath(g);
            }catch{}
        }
        return "";
    }
    static void Require(bool ok,string msg){if(!ok)throw new InvalidDataException(msg);}
    static void Extract(string folder,string resource,string name,bool zipped){
        using(Stream s=Assembly.GetExecutingAssembly().GetManifestResourceStream(resource))
        using(Stream output=File.Create(Path.Combine(folder,name))){
            if(zipped){using(var gz=new GZipStream(s,CompressionMode.Decompress))gz.CopyTo(output);}
            else s.CopyTo(output);
        }
    }
    static string Quote(string path){return "\""+path+"\"";}
    static void Engine(string dir,string pck,string scratch,string script){
        string scriptFile=Path.Combine(scratch,script);
        Require(File.Exists(pck)&&File.Exists(scriptFile),"找不到生成所需的文件。请重新解压补丁。");
        var pi=new ProcessStartInfo(Exe(dir),"--headless --main-pack "+Quote(pck)+" --script "+Quote(scriptFile)+" --quit-after 4 -- "+Quote(scratch));
        pi.WorkingDirectory=dir;
        pi.UseShellExecute=false;
        pi.CreateNoWindow=true;
        pi.WindowStyle=ProcessWindowStyle.Hidden;
        string profile=Path.Combine(scratch,"profile");
        Directory.CreateDirectory(profile);
        pi.EnvironmentVariables["APPDATA"]=profile;
        pi.EnvironmentVariables["LOCALAPPDATA"]=profile;
        using(var p=Process.Start(pi)){
            if(!p.WaitForExit(90000)){
                try{p.Kill();p.WaitForExit(3000);}catch{}
                throw new IOException("资源处理超时。请关闭游戏并确认原版可正常启动。");
            }
            switch(p.ExitCode){
                case 0:return;
                case 18:throw new IOException("界面或帮助页校验失败，请确认补丁版本及中文字体。");
                case 14:throw new IOException("系统缺少简体中文字体。请在 Windows 语言设置里安装简体中文的补充字体，再试一次。");
                case 12:throw new IOException("无法写入补丁目录，请换到有写入权限的文件夹。");
                default:throw new IOException("游戏资源处理失败（代码 "+p.ExitCode+"）。请确认原版完整、版本匹配，然后重新解压补丁。");
            }
        }
    }
    static void WritePack(string path,string scratch){
        string list=Path.Combine(scratch,"list.txt");
        Require(File.Exists(list),"游戏未生成资源清单。请检查游戏版本和补丁目录权限。");
        var names=File.ReadAllLines(list);
        Require(names.Length==56 && names.Distinct().Count()==names.Length,"生成的中文资源数量不正确。");
        var index=new Dictionary<string,long>();
        using(var f=File.Open(path,FileMode.Open,FileAccess.ReadWrite,FileShare.None))
        using(var r=new BinaryReader(f,Encoding.UTF8,true))
        using(var w=new BinaryWriter(f,Encoding.UTF8,true))
        using(var md=MD5.Create()){
            Require(f.Length==Size && r.ReadUInt32()==0x43504447 && r.ReadUInt32()==2,"资源包格式不匹配。");
            f.Position=24;long origin=r.ReadInt64();f.Position=96;
            int ct=r.ReadInt32();Require(ct==2613,"游戏资源清单不匹配。");
            for(int i=0;i<ct;++i){
                int len=r.ReadInt32();
                Require(len>0 && len<=8192,"资源名称格式错误。");
                string key=Encoding.UTF8.GetString(r.ReadBytes(len)).TrimEnd('\0');
                index.Add(key,f.Position);f.Position+=36;
            }
            for(int i=0;i<names.Length;++i){
                string name=names[i];
                Require(name.EndsWith(".gdc") || (name.StartsWith(".godot/exported/") && name.EndsWith(".scn")) || name=="world/data/comp_data.json" || name=="world/data/map_data.json" || (name.StartsWith(".godot/imported/")&&name.EndsWith(".fontdata")),"无法识别的补丁资源。");
                long at=index["res://"+name];
                byte[] buf=File.ReadAllBytes(Path.Combine(scratch,i+".dat"));
                Require(buf.Length>0,"中文资源为空。");
                f.Position=f.Length;
                while(f.Position%16!=0)w.Write((byte)0);
                long offset=f.Position;
                w.Write(buf);f.Position=at;
                w.Write(offset-origin);w.Write((long)buf.Length);w.Write(md.ComputeHash(buf));w.Write(0);
                f.Position=offset;
                Require(buf.SequenceEqual(r.ReadBytes(buf.Length)),"写入校验失败，请检查磁盘。");
            }
            f.Position=f.Length;while(f.Position%16!=0)w.Write((byte)0);
            f.Flush(true);
        }
    }
    internal static void Prepare(string dir,Action<int,string> update,bool play){
        Require(Exists(dir),"请选择包含 Homgard.exe 和 Homgard.pck 的原版游戏文件夹。\n可在 Steam 库右键 Homgard，选择“管理 → 浏览本地文件”。");
        dir=Path.GetFullPath(dir).TrimEnd('\\','/');
        Require(!Root.StartsWith(dir+"\\",StringComparison.OrdinalIgnoreCase),"请把启动器解压到游戏目录以外的单独文件夹，再打开。");
        Require(!dir.StartsWith(@"\\")&&!Root.StartsWith(@"\\"),"请将游戏和启动器放在本地磁盘。");
        Require(!Process.GetProcessesByName("Homgard").Any(),"Homgard 仍在运行。请先关闭游戏，再启动中文版。");
        Require(File.Exists(Path.Combine(dir,"steam_api64.dll"))&&File.Exists(Path.Combine(dir,"libgodotsteam.windows.template_release.x86_64.dll")),"缺少游戏组件，请在 Steam 验证游戏文件完整性。");
        const string mismatch="游戏版本不匹配。本补丁仅适配 Windows Steam 版 1.0.9（Build 26991761）。\n若原版已更新，请等待适配版本。";
        Require(new FileInfo(Pack(dir)).Length==Size,mismatch);
        update(5,"正在核对原版游戏…");
        Directory.CreateDirectory(Data);
        Require(Hash(Exe(dir))==ExeHash,mismatch);
        bool ready=File.Exists(Cache)&&File.Exists(Stamp)&&File.ReadAllText(Stamp)==Fingerprint(dir,Cache);
        if(!ready){
            Require(new DriveInfo(Path.GetPathRoot(Data)).AvailableFreeSpace>Size+50000000,"补丁所在磁盘空间不足，请至少留出 2.5 GB 可用空间。");
            string tmp=Path.Combine(Data,"build-"+Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(tmp);
            try{
                string dest=Path.Combine(tmp,"Story.pck");
                update(10,"正在复制并校验原版资源…");
                using(var s=File.OpenRead(Pack(dir)))
                using(var d=File.Create(dest))
                using(var hash=SHA256.Create()){
                    byte[] chunk=new byte[4*1024*1024];int n=0,percent=-1;
                    while((n=s.Read(chunk,0,chunk.Length))>0) {
                        d.Write(chunk,0,n);hash.TransformBlock(chunk,0,n,null,0);
                        int next=10+(int)(s.Position*60/Size);
                        if(percent!=next){percent=next;update(percent,"正在复制并校验原版资源…");}
                    }
                    hash.TransformFinalBlock(new byte[0],0,0);
                    Require(BitConverter.ToString(hash.Hash).Replace("-","")==PckHash,mismatch);
                }
                update(73,"正在生成译文、帮助页与中文字体配置…");
                Extract(tmp,"translation","zh.json",true);
                Extract(tmp,"builder","build.gd",false);Extract(tmp,"checker","test.gd",false);
                Engine(dir,Pack(dir),tmp,"build.gd");
                update(86,"正在写入独立中文包…");
                WritePack(dest,tmp);
                update(94,"正在验证剧情、地图与中文检索…");
                Engine(dir,dest,tmp,"test.gd");
                Require(File.Exists(Path.Combine(tmp,"pass.txt"))&&File.ReadAllText(Path.Combine(tmp,"pass.txt"))=="834","引擎验证没有完成。请确认系统已安装简体中文字体。");
                if(File.Exists(Cache))File.Replace(dest,Cache,null);
                else File.Move(dest,Cache);
                File.WriteAllText(Stamp,Fingerprint(dir,Cache));
            }finally{
                if(Path.GetDirectoryName(tmp)==Data && Path.GetFileName(tmp).StartsWith("build-")) {
                    try{Directory.Delete(tmp,true);}catch{}
                }
            }
        }
        File.WriteAllText(Config,dir);
        update(100,"中文包已就绪。");
        if(play){
            var pi=new ProcessStartInfo(Exe(dir),"--main-pack "+Quote(Cache));
            pi.WorkingDirectory=dir;pi.UseShellExecute=false;
            Process.Start(pi);
        }
    }
}

sealed class Window : Form {
    TextBox location=new TextBox();
    Button browse=new Button(),go=new Button();
    Label status=new Label();
    ProgressBar progress=new ProgressBar();
    bool busy=false;
    Color dark=Color.FromArgb(21,58,59);
    Color ink=Color.FromArgb(28,51,51);
    Color warm=Color.FromArgb(251,219,141);
    void LabelAt(string text, int x, int y, int w, int height, float size, Color color, bool bold, Control parent){
        Label l=new Label();
        l.Text=text;l.SetBounds(x,y,w,height);l.BackColor=Color.Transparent;l.ForeColor=color;
        l.Font=new Font("Microsoft YaHei UI",size,bold?FontStyle.Bold:FontStyle.Regular);
        l.TextAlign=ContentAlignment.MiddleLeft;l.UseMnemonic=false;parent.Controls.Add(l);
    }
    public Window(){
        Text="Homgard  ·  非官方简中补丁 v1.2";
        StartPosition=FormStartPosition.CenterScreen;
        FormBorderStyle=FormBorderStyle.FixedSingle;MaximizeBox=false;
        AutoScaleDimensions=new SizeF(96,96);AutoScaleMode=AutoScaleMode.Dpi;
        ClientSize=new Size(592,374);BackColor=Color.FromArgb(248,248,244);
        Font=new Font("Microsoft YaHei UI",10);
        ForeColor=ink;
        var banner=new Panel();banner.SetBounds(0,0,592,102);banner.BackColor=dark;Controls.Add(banner);
        LabelAt("Homgard    简中补丁  v1.2",24,10,520,48,20,Color.White,true,banner);
        LabelAt("834 篇剧情   /   地图、图鉴与规则   /   Steam 1.0.9",26,56,540,30,10,warm,false,banner);
        LabelAt("原版游戏目录",24,116,330,28,10,ink,true,this);
        location.SetBounds(27,152,438,30);location.Font=new Font("Segoe UI",11);Controls.Add(location);
        browse.SetBounds(475,149,90,33);browse.Text="浏览…";browse.FlatStyle=FlatStyle.System;Controls.Add(browse);
        browse.Click+=delegate{
            using(var d=new OpenFileDialog()){
                d.Title="选择 Steam 游戏目录中的 Homgard.exe";
                d.Filter="Homgard 游戏程序|Homgard.exe";d.CheckFileExists=true;
                if(Directory.Exists(location.Text))d.InitialDirectory=location.Text;
                if(d.ShowDialog(this)==DialogResult.OK) location.Text=Path.GetDirectoryName(d.FileName);
            }
        };
        LabelAt("首次使用请预留 2.5 GB 空间。补丁独立存放，原版文件保持不变。",24,191,554,28,9,ink,false,this);
        LabelAt("需要英文版时，请直接从 Steam 库启动。记忆支持中英文检索。",24,216,554,27,9,ink,false,this);
        progress.SetBounds(27,260,538,7);Controls.Add(progress);
        status.SetBounds(24,283,340,64);status.Font=new Font("Microsoft YaHei UI",9);
        status.TextAlign=ContentAlignment.MiddleLeft;Controls.Add(status);
        go.SetBounds(375,292,190,48);go.Text="启动中文版";go.BackColor=dark;go.ForeColor=Color.White;
        go.FlatStyle=FlatStyle.Flat;go.FlatAppearance.BorderSize=0;go.Cursor=Cursors.Hand;
        go.Font=new Font("Microsoft YaHei UI",11,FontStyle.Bold);Controls.Add(go);
        go.Click+=StartGame;AcceptButton=go;
        location.TextChanged+=delegate{status.Text=Patch.Exists(location.Text)?"已找到游戏。请先登录 Steam。":"点击“浏览”，选择 Homgard.exe。";};
        location.Text=Patch.Find();
        if(location.Text.Length==0)status.Text="点击“浏览”，选择 Homgard.exe。";
        FormClosing+=delegate(object o,FormClosingEventArgs e){if(busy)e.Cancel=true;};
    }
    void ShowProgress(int p,string s){progress.Value=p;status.Text=s;}
    async void StartGame(object sender,EventArgs args){
        if(busy)return;
        busy=true;go.Enabled=browse.Enabled=location.Enabled=false;go.Text="处理中…";
        string dir=location.Text.Trim().Trim('"');
        try{
            await Task.Run(()=>Patch.Prepare(dir,(p,s)=>Invoke(new Action<int,string>(ShowProgress),p,s),true));
            busy=false;Close();
        }catch(Exception e){
            busy=false;go.Enabled=browse.Enabled=location.Enabled=true;go.Text="重新尝试";
            ShowProgress(0,"启动未完成，原版游戏没有改动。");
            MessageBox.Show(this,Explain(e),"Homgard  ·  启动提示",MessageBoxButtons.OK,MessageBoxIcon.Warning);
        }
    }
    static string Explain(Exception ex){
        if(ex is UnauthorizedAccessException)return "无法写入文件。请完整解压到有写入权限的独立文件夹。";
        if(ex is PathTooLongException)return "文件路径过长，请解压到较短的路径再试。";
        if(ex is InvalidDataException || ex is IOException)return ex.Message;
        return "请关闭游戏，确认 Steam 原版可启动，并在本地独立文件夹重新解压补丁。\n详细信息："+ex.Message;
    }
    [STAThread]
    static int Main(string[] args){
        if(args.Length==2 && args[0]=="--prepare-only"){
            try{
                using(var log=new StreamWriter(Console.OpenStandardOutput(),new UTF8Encoding(false))){
                    log.AutoFlush=true;
                    Patch.Prepare(args[1],(p,s)=>{if(p%10==0) log.WriteLine(p+"% "+s);},false);
                }
                return 0;
            }catch(Exception e){
                using(var err=new StreamWriter(Console.OpenStandardError(),new UTF8Encoding(false)))err.WriteLine(Explain(e));
                return 1;
            }
        }
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new Window());
        return 0;
    }
}
