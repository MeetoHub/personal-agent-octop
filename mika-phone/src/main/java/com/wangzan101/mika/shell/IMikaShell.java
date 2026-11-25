/*
 * This file is auto-generated.  DO NOT MODIFY.
 * Using: C:\Users\19470\AppData\Local\Android\Sdk\build-tools\35.0.0\aidl.exe -pC:\Users\19470\AppData\Local\Android\Sdk\platforms\android-35\framework.aidl -IC:\Users\19470\AppData\Local\Temp\mika-aidl -oC:\Users\19470\AppData\Local\Temp\mika-aidl C:\Users\19470\AppData\Local\Temp\mika-aidl\com\wangzan101\mika\shell\IMikaShell.aidl
 */
package com.wangzan101.mika.shell;
// 运行在 shell 身份(uid 2000)进程里的常驻服务:经无线调试拉起的内置助手。
public interface IMikaShell extends android.os.IInterface
{
  /** Default implementation for IMikaShell. */
  public static class Default implements com.wangzan101.mika.shell.IMikaShell
  {
    @Override public int createDisplay(android.view.Surface surface, int width, int height, int dpi) throws android.os.RemoteException
    {
      return 0;
    }
    @Override public void releaseDisplay(int displayId) throws android.os.RemoteException
    {
    }
    // 0=已启动 1=用户正在主屏使用该 App(不启动,不打扰主屏) 2=没有可启动的入口 3=出错
    @Override public int startApp(int displayId, java.lang.String packageName) throws android.os.RemoteException
    {
      return 0;
    }
    @Override public int topTaskId(int displayId) throws android.os.RemoteException
    {
      return 0;
    }
    @Override public boolean moveTask(int taskId, int displayId) throws android.os.RemoteException
    {
      return false;
    }
    @Override public boolean injectKey(int displayId, int keyCode) throws android.os.RemoteException
    {
      return false;
    }
    @Override public boolean injectTap(int displayId, int x, int y) throws android.os.RemoteException
    {
      return false;
    }
    @Override public boolean setAudioMuted(java.lang.String packageName, boolean muted) throws android.os.RemoteException
    {
      return false;
    }
    // 冷启动:先结束该 App 的进程再启动;返回值同 startApp,用户正在主屏使用时不结束、返回 1;
    // App 在 Mika 的屏以外还有任务时不结束,改为普通启动并返回 4
    @Override public int restartApp(int displayId, java.lang.String packageName) throws android.os.RemoteException
    {
      return 0;
    }
    // 该包当前的 PLAY_AUDIO 模式(allow/ignore/default…);读不到返回 null
    @Override public java.lang.String getAudioMode(java.lang.String packageName) throws android.os.RemoteException
    {
      return null;
    }
    // 把 PLAY_AUDIO 设回指定模式;用于 Mika 异常退出后按持久化记录恢复
    @Override public boolean setAudioMode(java.lang.String packageName, java.lang.String mode) throws android.os.RemoteException
    {
      return false;
    }
    // 任务所在的屏;任务已不存在返回 -1
    @Override public int displayOfTask(int taskId) throws android.os.RemoteException
    {
      return 0;
    }
    // 任务最上面页面所属的包;任务不存在返回 null
    @Override public java.lang.String packageOfTask(int taskId) throws android.os.RemoteException
    {
      return null;
    }
    // 以 shell 身份把剪贴板设成这段纯文字(不弹系统的「已复制」浮层),供粘贴到只认真实输入的编辑区。
    // 内容标为敏感(API 33+)。第一次设置前记下原剪贴板;读不到原剪贴板时不动它。返回 0=已设置 1=读不到原剪贴板(未改动) 2=出错
    @Override public int setClipText(java.lang.String text) throws android.os.RemoteException
    {
      return 0;
    }
    // 还原 setClipText 之前的剪贴板(原先为空则清空);已被用户换掉时不动并视为完成,此刻读不到则保留记录、返回 false 待下次再还原
    @Override public boolean restoreClip() throws android.os.RemoteException
    {
      return false;
    }
    // 打开链接或安卓设置页(action 为空时按 VIEW 打开 uri;packageName 限定由哪个 App 打开)。
    // 返回值同 startApp,另有 5=没有 App 能打开 6=链接不允许;解析出的 App 在主屏有任务时不启动、返回 1
    @Override public int startView(int displayId, java.lang.String action, java.lang.String uri, java.lang.String packageName) throws android.os.RemoteException
    {
      return 0;
    }
    // 该包的任务所在的 Mika 虚拟屏(并行任务查冲突用);不在 Mika 的任何一块屏上返回 -1
    @Override public int displayOfPackage(java.lang.String packageName) throws android.os.RemoteException
    {
      return 0;
    }
    // setClipText 之前用户剪贴板的文字(原先为空或不是文字时为空串);没有待还原的返回 null。供 Mika 加密留底,进程被杀后还原
    @Override public java.lang.String savedClipText() throws android.os.RemoteException
    {
      return null;
    }
    // 剪贴板仍是 Mika 放进去的 ours 时,换回用户原来的文字 original(空串则清空);已被用户换掉时不动
    // 已还原、用户已换掉或已不需要还原返回 true;此刻读不到或写入失败返回 false,调用方保留加密留底
    @Override public boolean restoreClipText(java.lang.String original, java.lang.String ours) throws android.os.RemoteException
    {
      return false;
    }
    // 服务所在进程的 [uid, pid];Mika 收下内置助手的 Binder 前据此确认它就在来交接的那个进程里
    @Override public int[] identity() throws android.os.RemoteException
    {
      return null;
    }
    // 撤掉 Mika 这次绑定留下的改动(还原剪贴板、解除静音、释放所有虚拟屏),进程不退出;内置助手解绑时用
    @Override public void releaseAll() throws android.os.RemoteException
    {
    }
    // 以 shell 身份连 Mika 自己 WebView 的调试套接字(抽象名 webview_devtools_remote_<pid>,pid 须是 Mika 的进程),
    // 把连好的套接字交回;名字不合规矩或连不上返回 null。Mika 自己直连被系统拦下时用
    @Override public android.os.ParcelFileDescriptor openDevtoolsSocket(java.lang.String name) throws android.os.RemoteException
    {
      return null;
    }
    // 在本任务已建好的虚拟屏上下文中，以 shell 身份执行命令；返回 exitCode 和 output。
    @Override public android.os.Bundle runSystemCommand(int displayId, java.lang.String command) throws android.os.RemoteException
    {
      return null;
    }
    // 当前虚拟屏最上面 Activity 的完整类名；没有任务时返回 null。
    @Override public java.lang.String topActivity(int displayId) throws android.os.RemoteException
    {
      return null;
    }
    // 往这块屏发 Ctrl+键(只放行 A 全选、V 粘贴):0=按下未投递 1=完整按键已投递 2=可能只投递了一部分
    @Override public int injectCtrlKey(int displayId, int keyCode) throws android.os.RemoteException
    {
      return 0;
    }
    // `pm list users` 的原样输出;出错为 null
    @Override public java.lang.String listUsers() throws android.os.RemoteException
    {
      return null;
    }
    // `pm list packages --user <userId>` 的原样输出;出错为 null
    @Override public java.lang.String listPackages(int userId) throws android.os.RemoteException
    {
      return null;
    }
    // 该包是系统自带的(含更新过的系统 App);查不到返回 false
    @Override public boolean isSystemPackage(java.lang.String packageName) throws android.os.RemoteException
    {
      return false;
    }
    // 把一段文字分享给该包(ACTION_SEND text/plain,EXTRA_TEXT),启动到这块屏;返回值同 startApp,另有 5=该包没有收文字分享的页面;
    // 该包在主屏有任务时不启动、返回 1
    @Override public int startShare(int displayId, java.lang.String packageName, java.lang.String text) throws android.os.RemoteException
    {
      return 0;
    }
    // 从现在起盯着主屏 windowMs:这段时间里主屏最上面换了的任务都记下(见 mainArrivals);返回此刻主屏最上面的任务,没有为 -1。
    // Agent 每个动作之前调:App 不从自己在 Mika 屏上的页面、而是从后台打开另一个 App 时,系统把它放到主屏,Mika 据此认出、挪回来
    @Override public int watchMainScreen(int windowMs) throws android.os.RemoteException
    {
      return 0;
    }
    // sinceUptimeMs(SystemClock.uptimeMillis)之后主屏冒到最上面的任务,先后排;字段见 MainScreenWatch.toBundle。出错为 null
    @Override public android.os.Bundle mainArrivals(long sinceUptimeMs) throws android.os.RemoteException
    {
      return null;
    }
    // 任务所属的用户(分身、工作资料是别的用户);任务不存在返回 -1
    @Override public int userOfTask(int taskId) throws android.os.RemoteException
    {
      return 0;
    }
    // 在 Mika 自己的屏上按一根手指的一笔触摸:times[i] 毫秒(相对按下)时手指在 (xs[i], ys[i]);第一个点按下,最后一个点抬起。
    // 按时间逐个注入,注完才返回(至多约 10 秒);不是 Mika 的屏、参数不对或按下没注入成功返回 false
    @Override public boolean injectStroke(int displayId, int[] xs, int[] ys, long[] times) throws android.os.RemoteException
    {
      return false;
    }
    // 系统动作(设闹钟、计时器、打开闹钟列表、打开预填的新日程,见 SystemIntents;别的 intent 一律不启动),启动到这块屏。
    // 先以 shell 身份启动;接手的页面要求 Mika 有的权限(如设闹钟)而 shell 没有时,改为发出 Mika 做好的 asMika(以 Mika 的身份启动、
    // 屏仍是这块)。返回值同 startView:5=没有页面接,6=不在放行之列;接手的 App 在主屏有任务时不启动、返回 1
    @Override public int startSystemAction(int displayId, android.content.Intent intent, android.app.PendingIntent asMika) throws android.os.RemoteException
    {
      return 0;
    }
    // 以 shell 身份跑一条设置用的命令(授权、无障碍列表等;和经已配对的无线调试跑一样),不限于某块屏;返回 exitCode 和 output。
    // 助手是电脑经 USB 起的、没配对过无线调试时,Mika 的这类命令只能经这里
    @Override public android.os.Bundle runCommand(java.lang.String command) throws android.os.RemoteException
    {
      return null;
    }
    // Mika 的进程被杀后助手要不要把它拉起来(RestoreWish.flags:1=拉起来 2=拉起来前写回无障碍服务)。
    // 助手读不到 Mika 的设置,只记最后交来的这一份;Mika 每次交接后和心愿变了时都交一次
    @Override public void setRestoreWish(int flags) throws android.os.RemoteException
    {
    }
    // 能打开里面 App 的那几份别的用户(分身、工作资料一类;规则见 AppCopies):users=int[] 编号,summary=给诊断信息的一行
    // (编号、标记、类型、资料组,不含名字和装了什么);读不到用户为 null
    @Override public android.os.Bundle appCopyUsers() throws android.os.RemoteException
    {
      return null;
    }
    // 在另一份用户 userId 里打开该包,启动到这块屏;只认 appCopyUsers 列出的那几份,别的返回 8。返回值同 startApp / restartApp。
    // 主屏、Mika 另一块屏上的占用只看这一份(包名 + 用户):用户在主屏用着本来那份时不挡这一份,反过来也一样。
    // cold 时只结束这份用户里的进程,另一份不动;userId 是 Mika 自己的用户时等同 startApp / restartApp
    @Override public int startAppInUser(int displayId, java.lang.String packageName, int userId, boolean cold) throws android.os.RemoteException
    {
      return 0;
    }
    // 该包在 userId 那份用户里的任务所在的 Mika 虚拟屏;不在 Mika 的任何一块屏上返回 -1
    @Override public int displayOfPackageInUser(java.lang.String packageName, int userId) throws android.os.RemoteException
    {
      return 0;
    }
    // 主屏设备准备,与虚拟屏按键白名单分开;凭据只经 Binder 传入,不经 shell 命令行。
    @Override public boolean wakeDevice() throws android.os.RemoteException
    {
      return false;
    }
    @Override public boolean dismissDeviceKeyguard() throws android.os.RemoteException
    {
      return false;
    }
    // clear=输入前要回删的已有字符数(空框为 0,避免在部分系统上空框 DEL 关掉密码页)
    @Override public boolean enterDeviceCredential(int kind, byte[] credential, int clear) throws android.os.RemoteException
    {
      return false;
    }
    // 同 getAudioMode / setAudioMuted / setAudioMode,作用在 userId 那份用户里的那份(分身、工作资料);
    // userId 是 Mika 自己的用户时等同原来的几个。PLAY_AUDIO 按包 + 用户分开设,两份互不影响
    @Override public java.lang.String getAudioModeInUser(java.lang.String packageName, int userId) throws android.os.RemoteException
    {
      return null;
    }
    @Override public boolean setAudioMutedInUser(java.lang.String packageName, int userId, boolean muted) throws android.os.RemoteException
    {
      return false;
    }
    @Override public boolean setAudioModeInUser(java.lang.String packageName, int userId, java.lang.String mode) throws android.os.RemoteException
    {
      return false;
    }
    // 该包(userId 那份)在主屏上有看得见的任务,即用户正在主屏用它;看不清主屏时返回 true
    @Override public boolean visibleOnMainScreen(java.lang.String packageName, int userId) throws android.os.RemoteException
    {
      return false;
    }
    // 任务结束:按规则处理这块屏上的 App(见 AppsAfterTask),再释放这块屏。留下的挪到主屏、排在最后面(不到用户眼前),
    // 正在出声的和 close 里的随屏关掉。keep / close 是模型标过的键(包名,另一份为 包名@用户)。
    // 返回 AppsAfterTask.KEY_* :kept=留下的键,closed=关掉的「键:原因」,note=挪不了时的一句原因(可为空)。不是 Mika 的屏为 null
    @Override public android.os.Bundle finishDisplay(int displayId, java.lang.String[] keep, java.lang.String[] close) throws android.os.RemoteException
    {
      return null;
    }
    // 安全锁屏还停在通知/指纹页时,做一次定向给 SystemUI 的通用上滑;不含凭据。
    @Override public boolean revealDeviceCredential() throws android.os.RemoteException
    {
      return false;
    }
    // 只在 Mika 的虚拟屏、指定的最前面任务里,把可打印 ASCII 作为键盘事件输入;不发送控制字符
    // 0=未发送 1=全部事件已投递 2=投递不确定(可能只输入了前缀)
    @Override public int injectAsciiText(int displayId, int taskId, java.lang.String packageName, java.lang.String text) throws android.os.RemoteException
    {
      return 0;
    }
    // 对 SystemUI 做一次定向点击,用于生物识别优先锁屏页上「用密码解锁」这类回退按钮;不含凭据。
    @Override public boolean revealDeviceCredentialTap(int x, int y) throws android.os.RemoteException
    {
      return false;
    }
    // 通话音频独立于通话控制。0=自动,1=直连运营商音频,2=Android PSTN 重定向。
    @Override public android.os.Bundle probeCallAudio(int mode) throws android.os.RemoteException
    {
      return null;
    }
    // 仅 ACTIVE 运营商通话；owner 每通独立，死亡时停止。下行可读/上行可写的匿名管道均为单声道 PCM16LE。
    @Override public android.os.Bundle openCallAudio(int mode, android.os.IBinder owner) throws android.os.RemoteException
    {
      return null;
    }
    @Override public void stopCallAudio(android.os.IBinder owner) throws android.os.RemoteException
    {
    }
    @Override public boolean flushCallAudio(android.os.IBinder owner) throws android.os.RemoteException
    {
      return false;
    }
    @Override public android.os.Bundle callAudioStats(android.os.IBinder owner) throws android.os.RemoteException
    {
      return null;
    }
    // 当前用户的 /sdcard 或 /storage/emulated/<user> 绝对路径,按名称排序;首次 afterName=null,limit 为 1..128。
    // status=ok/not_found/denied/not_directory/invalid/io_error;成功时 names、types
    // (0=其他或链接 1=普通文件 2=目录)等长,next 非空时传给下一页;目录变化时不保证快照。
    @Override public android.os.Bundle listFiles(java.lang.String path, java.lang.String afterName, int limit) throws android.os.RemoteException
    {
      return null;
    }
    // 只读打开普通文件;结果 status=ok/not_found/denied/not_file/invalid/io_error,
    // 成功时 fd 为 ParcelFileDescriptor,调用方负责关闭。路径按 shell 的权限访问。
    @Override public android.os.Bundle openFile(java.lang.String path) throws android.os.RemoteException
    {
      return null;
    }
    // 只读、有界搜索；返回 status、paths、visited、truncated 和可选 reason。
    @Override public android.os.Bundle searchFiles(java.lang.String path, java.lang.String name, java.lang.String extension, long modifiedAfter, long modifiedBefore, int maxDepth, int maxEntries, int timeoutMs) throws android.os.RemoteException
    {
      return null;
    }
    // Replace the device-file bridge policy. Empty roots deny all access; protocol and revision are separate.
    @Override public android.os.Bundle setDeviceFilePolicy(int protocol, java.lang.String session, long revision, java.lang.String[] roots, boolean[] recursive) throws android.os.RemoteException
    {
      return null;
    }
    // 把工作区里的一个文件分享给一个包:ACTION_SEND + EXTRA_STREAM,content URI 已授权可读;只打开分享页,不发出。
    @Override public int startShareFile(int displayId, java.lang.String packageName, java.lang.String uri, java.lang.String mime, java.lang.String text) throws android.os.RemoteException
    {
      return 0;
    }
    // 原地改变 Mika 虚拟屏尺寸并替换接收画面的 Surface，保留屏上的任务。
    @Override public boolean resizeDisplay(int displayId, android.view.Surface surface, int width, int height, int dpi) throws android.os.RemoteException
    {
      return false;
    }
    // 沿用早先定下的销毁事务号;AIDL 要求要么全部方法编号要么都不编号
    @Override public void destroy() throws android.os.RemoteException
    {
    }
    @Override
    public android.os.IBinder asBinder() {
      return null;
    }
  }
  /** Local-side IPC implementation stub class. */
  public static abstract class Stub extends android.os.Binder implements com.wangzan101.mika.shell.IMikaShell
  {
    /** Construct the stub at attach it to the interface. */
    @SuppressWarnings("this-escape")
    public Stub()
    {
      this.attachInterface(this, DESCRIPTOR);
    }
    /**
     * Cast an IBinder object into an com.wangzan101.mika.shell.IMikaShell interface,
     * generating a proxy if needed.
     */
    public static com.wangzan101.mika.shell.IMikaShell asInterface(android.os.IBinder obj)
    {
      if ((obj==null)) {
        return null;
      }
      android.os.IInterface iin = obj.queryLocalInterface(DESCRIPTOR);
      if (((iin!=null)&&(iin instanceof com.wangzan101.mika.shell.IMikaShell))) {
        return ((com.wangzan101.mika.shell.IMikaShell)iin);
      }
      return new com.wangzan101.mika.shell.IMikaShell.Stub.Proxy(obj);
    }
    @Override public android.os.IBinder asBinder()
    {
      return this;
    }
    @Override public boolean onTransact(int code, android.os.Parcel data, android.os.Parcel reply, int flags) throws android.os.RemoteException
    {
      java.lang.String descriptor = DESCRIPTOR;
      if (code >= android.os.IBinder.FIRST_CALL_TRANSACTION && code <= android.os.IBinder.LAST_CALL_TRANSACTION) {
        data.enforceInterface(descriptor);
      }
      if (code == INTERFACE_TRANSACTION) {
        reply.writeString(descriptor);
        return true;
      }
      switch (code)
      {
        case TRANSACTION_createDisplay:
        {
          android.view.Surface _arg0;
          _arg0 = _Parcel.readTypedObject(data, android.view.Surface.CREATOR);
          int _arg1;
          _arg1 = data.readInt();
          int _arg2;
          _arg2 = data.readInt();
          int _arg3;
          _arg3 = data.readInt();
          int _result = this.createDisplay(_arg0, _arg1, _arg2, _arg3);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_releaseDisplay:
        {
          int _arg0;
          _arg0 = data.readInt();
          this.releaseDisplay(_arg0);
          reply.writeNoException();
          break;
        }
        case TRANSACTION_startApp:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          int _result = this.startApp(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_topTaskId:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _result = this.topTaskId(_arg0);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_moveTask:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _arg1;
          _arg1 = data.readInt();
          boolean _result = this.moveTask(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_injectKey:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _arg1;
          _arg1 = data.readInt();
          boolean _result = this.injectKey(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_injectTap:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _arg1;
          _arg1 = data.readInt();
          int _arg2;
          _arg2 = data.readInt();
          boolean _result = this.injectTap(_arg0, _arg1, _arg2);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_setAudioMuted:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          boolean _arg1;
          _arg1 = (0!=data.readInt());
          boolean _result = this.setAudioMuted(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_restartApp:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          int _result = this.restartApp(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_getAudioMode:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          java.lang.String _result = this.getAudioMode(_arg0);
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_setAudioMode:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          java.lang.String _arg1;
          _arg1 = data.readString();
          boolean _result = this.setAudioMode(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_displayOfTask:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _result = this.displayOfTask(_arg0);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_packageOfTask:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _result = this.packageOfTask(_arg0);
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_setClipText:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _result = this.setClipText(_arg0);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_restoreClip:
        {
          boolean _result = this.restoreClip();
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_startView:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          java.lang.String _arg2;
          _arg2 = data.readString();
          java.lang.String _arg3;
          _arg3 = data.readString();
          int _result = this.startView(_arg0, _arg1, _arg2, _arg3);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_displayOfPackage:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _result = this.displayOfPackage(_arg0);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_savedClipText:
        {
          java.lang.String _result = this.savedClipText();
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_restoreClipText:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          java.lang.String _arg1;
          _arg1 = data.readString();
          boolean _result = this.restoreClipText(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_identity:
        {
          int[] _result = this.identity();
          reply.writeNoException();
          reply.writeIntArray(_result);
          break;
        }
        case TRANSACTION_releaseAll:
        {
          this.releaseAll();
          reply.writeNoException();
          break;
        }
        case TRANSACTION_openDevtoolsSocket:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          android.os.ParcelFileDescriptor _result = this.openDevtoolsSocket(_arg0);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_runSystemCommand:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          android.os.Bundle _result = this.runSystemCommand(_arg0, _arg1);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_topActivity:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _result = this.topActivity(_arg0);
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_injectCtrlKey:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _arg1;
          _arg1 = data.readInt();
          int _result = this.injectCtrlKey(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_listUsers:
        {
          java.lang.String _result = this.listUsers();
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_listPackages:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _result = this.listPackages(_arg0);
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_isSystemPackage:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          boolean _result = this.isSystemPackage(_arg0);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_startShare:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          java.lang.String _arg2;
          _arg2 = data.readString();
          int _result = this.startShare(_arg0, _arg1, _arg2);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_watchMainScreen:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _result = this.watchMainScreen(_arg0);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_mainArrivals:
        {
          long _arg0;
          _arg0 = data.readLong();
          android.os.Bundle _result = this.mainArrivals(_arg0);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_userOfTask:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _result = this.userOfTask(_arg0);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_injectStroke:
        {
          int _arg0;
          _arg0 = data.readInt();
          int[] _arg1;
          _arg1 = data.createIntArray();
          int[] _arg2;
          _arg2 = data.createIntArray();
          long[] _arg3;
          _arg3 = data.createLongArray();
          boolean _result = this.injectStroke(_arg0, _arg1, _arg2, _arg3);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_startSystemAction:
        {
          int _arg0;
          _arg0 = data.readInt();
          android.content.Intent _arg1;
          _arg1 = _Parcel.readTypedObject(data, android.content.Intent.CREATOR);
          android.app.PendingIntent _arg2;
          _arg2 = _Parcel.readTypedObject(data, android.app.PendingIntent.CREATOR);
          int _result = this.startSystemAction(_arg0, _arg1, _arg2);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_runCommand:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          android.os.Bundle _result = this.runCommand(_arg0);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_setRestoreWish:
        {
          int _arg0;
          _arg0 = data.readInt();
          this.setRestoreWish(_arg0);
          reply.writeNoException();
          break;
        }
        case TRANSACTION_appCopyUsers:
        {
          android.os.Bundle _result = this.appCopyUsers();
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_startAppInUser:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          int _arg2;
          _arg2 = data.readInt();
          boolean _arg3;
          _arg3 = (0!=data.readInt());
          int _result = this.startAppInUser(_arg0, _arg1, _arg2, _arg3);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_displayOfPackageInUser:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _arg1;
          _arg1 = data.readInt();
          int _result = this.displayOfPackageInUser(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_wakeDevice:
        {
          boolean _result = this.wakeDevice();
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_dismissDeviceKeyguard:
        {
          boolean _result = this.dismissDeviceKeyguard();
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_enterDeviceCredential:
        {
          int _arg0;
          _arg0 = data.readInt();
          byte[] _arg1;
          _arg1 = data.createByteArray();
          int _arg2;
          _arg2 = data.readInt();
          boolean _result = this.enterDeviceCredential(_arg0, _arg1, _arg2);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_getAudioModeInUser:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _arg1;
          _arg1 = data.readInt();
          java.lang.String _result = this.getAudioModeInUser(_arg0, _arg1);
          reply.writeNoException();
          reply.writeString(_result);
          break;
        }
        case TRANSACTION_setAudioMutedInUser:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _arg1;
          _arg1 = data.readInt();
          boolean _arg2;
          _arg2 = (0!=data.readInt());
          boolean _result = this.setAudioMutedInUser(_arg0, _arg1, _arg2);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_setAudioModeInUser:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _arg1;
          _arg1 = data.readInt();
          java.lang.String _arg2;
          _arg2 = data.readString();
          boolean _result = this.setAudioModeInUser(_arg0, _arg1, _arg2);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_visibleOnMainScreen:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          int _arg1;
          _arg1 = data.readInt();
          boolean _result = this.visibleOnMainScreen(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_finishDisplay:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String[] _arg1;
          _arg1 = data.createStringArray();
          java.lang.String[] _arg2;
          _arg2 = data.createStringArray();
          android.os.Bundle _result = this.finishDisplay(_arg0, _arg1, _arg2);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_revealDeviceCredential:
        {
          boolean _result = this.revealDeviceCredential();
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_injectAsciiText:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _arg1;
          _arg1 = data.readInt();
          java.lang.String _arg2;
          _arg2 = data.readString();
          java.lang.String _arg3;
          _arg3 = data.readString();
          int _result = this.injectAsciiText(_arg0, _arg1, _arg2, _arg3);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_revealDeviceCredentialTap:
        {
          int _arg0;
          _arg0 = data.readInt();
          int _arg1;
          _arg1 = data.readInt();
          boolean _result = this.revealDeviceCredentialTap(_arg0, _arg1);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_probeCallAudio:
        {
          int _arg0;
          _arg0 = data.readInt();
          android.os.Bundle _result = this.probeCallAudio(_arg0);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_openCallAudio:
        {
          int _arg0;
          _arg0 = data.readInt();
          android.os.IBinder _arg1;
          _arg1 = data.readStrongBinder();
          android.os.Bundle _result = this.openCallAudio(_arg0, _arg1);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_stopCallAudio:
        {
          android.os.IBinder _arg0;
          _arg0 = data.readStrongBinder();
          this.stopCallAudio(_arg0);
          reply.writeNoException();
          break;
        }
        case TRANSACTION_flushCallAudio:
        {
          android.os.IBinder _arg0;
          _arg0 = data.readStrongBinder();
          boolean _result = this.flushCallAudio(_arg0);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_callAudioStats:
        {
          android.os.IBinder _arg0;
          _arg0 = data.readStrongBinder();
          android.os.Bundle _result = this.callAudioStats(_arg0);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_listFiles:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          java.lang.String _arg1;
          _arg1 = data.readString();
          int _arg2;
          _arg2 = data.readInt();
          android.os.Bundle _result = this.listFiles(_arg0, _arg1, _arg2);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_openFile:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          android.os.Bundle _result = this.openFile(_arg0);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_searchFiles:
        {
          java.lang.String _arg0;
          _arg0 = data.readString();
          java.lang.String _arg1;
          _arg1 = data.readString();
          java.lang.String _arg2;
          _arg2 = data.readString();
          long _arg3;
          _arg3 = data.readLong();
          long _arg4;
          _arg4 = data.readLong();
          int _arg5;
          _arg5 = data.readInt();
          int _arg6;
          _arg6 = data.readInt();
          int _arg7;
          _arg7 = data.readInt();
          android.os.Bundle _result = this.searchFiles(_arg0, _arg1, _arg2, _arg3, _arg4, _arg5, _arg6, _arg7);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_setDeviceFilePolicy:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          long _arg2;
          _arg2 = data.readLong();
          java.lang.String[] _arg3;
          _arg3 = data.createStringArray();
          boolean[] _arg4;
          _arg4 = data.createBooleanArray();
          android.os.Bundle _result = this.setDeviceFilePolicy(_arg0, _arg1, _arg2, _arg3, _arg4);
          reply.writeNoException();
          _Parcel.writeTypedObject(reply, _result, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE);
          break;
        }
        case TRANSACTION_startShareFile:
        {
          int _arg0;
          _arg0 = data.readInt();
          java.lang.String _arg1;
          _arg1 = data.readString();
          java.lang.String _arg2;
          _arg2 = data.readString();
          java.lang.String _arg3;
          _arg3 = data.readString();
          java.lang.String _arg4;
          _arg4 = data.readString();
          int _result = this.startShareFile(_arg0, _arg1, _arg2, _arg3, _arg4);
          reply.writeNoException();
          reply.writeInt(_result);
          break;
        }
        case TRANSACTION_resizeDisplay:
        {
          int _arg0;
          _arg0 = data.readInt();
          android.view.Surface _arg1;
          _arg1 = _Parcel.readTypedObject(data, android.view.Surface.CREATOR);
          int _arg2;
          _arg2 = data.readInt();
          int _arg3;
          _arg3 = data.readInt();
          int _arg4;
          _arg4 = data.readInt();
          boolean _result = this.resizeDisplay(_arg0, _arg1, _arg2, _arg3, _arg4);
          reply.writeNoException();
          reply.writeInt(((_result)?(1):(0)));
          break;
        }
        case TRANSACTION_destroy:
        {
          this.destroy();
          reply.writeNoException();
          break;
        }
        default:
        {
          return super.onTransact(code, data, reply, flags);
        }
      }
      return true;
    }
    private static class Proxy implements com.wangzan101.mika.shell.IMikaShell
    {
      private android.os.IBinder mRemote;
      Proxy(android.os.IBinder remote)
      {
        mRemote = remote;
      }
      @Override public android.os.IBinder asBinder()
      {
        return mRemote;
      }
      public java.lang.String getInterfaceDescriptor()
      {
        return DESCRIPTOR;
      }
      @Override public int createDisplay(android.view.Surface surface, int width, int height, int dpi) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _Parcel.writeTypedObject(_data, surface, 0);
          _data.writeInt(width);
          _data.writeInt(height);
          _data.writeInt(dpi);
          boolean _status = mRemote.transact(Stub.TRANSACTION_createDisplay, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public void releaseDisplay(int displayId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_releaseDisplay, _data, _reply, 0);
          _reply.readException();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
      }
      // 0=已启动 1=用户正在主屏使用该 App(不启动,不打扰主屏) 2=没有可启动的入口 3=出错
      @Override public int startApp(int displayId, java.lang.String packageName) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(packageName);
          boolean _status = mRemote.transact(Stub.TRANSACTION_startApp, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public int topTaskId(int displayId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_topTaskId, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean moveTask(int taskId, int displayId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(taskId);
          _data.writeInt(displayId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_moveTask, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean injectKey(int displayId, int keyCode) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeInt(keyCode);
          boolean _status = mRemote.transact(Stub.TRANSACTION_injectKey, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean injectTap(int displayId, int x, int y) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeInt(x);
          _data.writeInt(y);
          boolean _status = mRemote.transact(Stub.TRANSACTION_injectTap, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean setAudioMuted(java.lang.String packageName, boolean muted) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeInt(((muted)?(1):(0)));
          boolean _status = mRemote.transact(Stub.TRANSACTION_setAudioMuted, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 冷启动:先结束该 App 的进程再启动;返回值同 startApp,用户正在主屏使用时不结束、返回 1;
      // App 在 Mika 的屏以外还有任务时不结束,改为普通启动并返回 4
      @Override public int restartApp(int displayId, java.lang.String packageName) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(packageName);
          boolean _status = mRemote.transact(Stub.TRANSACTION_restartApp, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 该包当前的 PLAY_AUDIO 模式(allow/ignore/default…);读不到返回 null
      @Override public java.lang.String getAudioMode(java.lang.String packageName) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          boolean _status = mRemote.transact(Stub.TRANSACTION_getAudioMode, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 把 PLAY_AUDIO 设回指定模式;用于 Mika 异常退出后按持久化记录恢复
      @Override public boolean setAudioMode(java.lang.String packageName, java.lang.String mode) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeString(mode);
          boolean _status = mRemote.transact(Stub.TRANSACTION_setAudioMode, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 任务所在的屏;任务已不存在返回 -1
      @Override public int displayOfTask(int taskId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(taskId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_displayOfTask, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 任务最上面页面所属的包;任务不存在返回 null
      @Override public java.lang.String packageOfTask(int taskId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(taskId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_packageOfTask, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 以 shell 身份把剪贴板设成这段纯文字(不弹系统的「已复制」浮层),供粘贴到只认真实输入的编辑区。
      // 内容标为敏感(API 33+)。第一次设置前记下原剪贴板;读不到原剪贴板时不动它。返回 0=已设置 1=读不到原剪贴板(未改动) 2=出错
      @Override public int setClipText(java.lang.String text) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(text);
          boolean _status = mRemote.transact(Stub.TRANSACTION_setClipText, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 还原 setClipText 之前的剪贴板(原先为空则清空);已被用户换掉时不动并视为完成,此刻读不到则保留记录、返回 false 待下次再还原
      @Override public boolean restoreClip() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_restoreClip, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 打开链接或安卓设置页(action 为空时按 VIEW 打开 uri;packageName 限定由哪个 App 打开)。
      // 返回值同 startApp,另有 5=没有 App 能打开 6=链接不允许;解析出的 App 在主屏有任务时不启动、返回 1
      @Override public int startView(int displayId, java.lang.String action, java.lang.String uri, java.lang.String packageName) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(action);
          _data.writeString(uri);
          _data.writeString(packageName);
          boolean _status = mRemote.transact(Stub.TRANSACTION_startView, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 该包的任务所在的 Mika 虚拟屏(并行任务查冲突用);不在 Mika 的任何一块屏上返回 -1
      @Override public int displayOfPackage(java.lang.String packageName) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          boolean _status = mRemote.transact(Stub.TRANSACTION_displayOfPackage, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // setClipText 之前用户剪贴板的文字(原先为空或不是文字时为空串);没有待还原的返回 null。供 Mika 加密留底,进程被杀后还原
      @Override public java.lang.String savedClipText() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_savedClipText, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 剪贴板仍是 Mika 放进去的 ours 时,换回用户原来的文字 original(空串则清空);已被用户换掉时不动
      // 已还原、用户已换掉或已不需要还原返回 true;此刻读不到或写入失败返回 false,调用方保留加密留底
      @Override public boolean restoreClipText(java.lang.String original, java.lang.String ours) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(original);
          _data.writeString(ours);
          boolean _status = mRemote.transact(Stub.TRANSACTION_restoreClipText, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 服务所在进程的 [uid, pid];Mika 收下内置助手的 Binder 前据此确认它就在来交接的那个进程里
      @Override public int[] identity() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int[] _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_identity, _data, _reply, 0);
          _reply.readException();
          _result = _reply.createIntArray();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 撤掉 Mika 这次绑定留下的改动(还原剪贴板、解除静音、释放所有虚拟屏),进程不退出;内置助手解绑时用
      @Override public void releaseAll() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_releaseAll, _data, _reply, 0);
          _reply.readException();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
      }
      // 以 shell 身份连 Mika 自己 WebView 的调试套接字(抽象名 webview_devtools_remote_<pid>,pid 须是 Mika 的进程),
      // 把连好的套接字交回;名字不合规矩或连不上返回 null。Mika 自己直连被系统拦下时用
      @Override public android.os.ParcelFileDescriptor openDevtoolsSocket(java.lang.String name) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.ParcelFileDescriptor _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(name);
          boolean _status = mRemote.transact(Stub.TRANSACTION_openDevtoolsSocket, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.ParcelFileDescriptor.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 在本任务已建好的虚拟屏上下文中，以 shell 身份执行命令；返回 exitCode 和 output。
      @Override public android.os.Bundle runSystemCommand(int displayId, java.lang.String command) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(command);
          boolean _status = mRemote.transact(Stub.TRANSACTION_runSystemCommand, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 当前虚拟屏最上面 Activity 的完整类名；没有任务时返回 null。
      @Override public java.lang.String topActivity(int displayId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_topActivity, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 往这块屏发 Ctrl+键(只放行 A 全选、V 粘贴):0=按下未投递 1=完整按键已投递 2=可能只投递了一部分
      @Override public int injectCtrlKey(int displayId, int keyCode) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeInt(keyCode);
          boolean _status = mRemote.transact(Stub.TRANSACTION_injectCtrlKey, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // `pm list users` 的原样输出;出错为 null
      @Override public java.lang.String listUsers() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_listUsers, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // `pm list packages --user <userId>` 的原样输出;出错为 null
      @Override public java.lang.String listPackages(int userId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(userId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_listPackages, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 该包是系统自带的(含更新过的系统 App);查不到返回 false
      @Override public boolean isSystemPackage(java.lang.String packageName) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          boolean _status = mRemote.transact(Stub.TRANSACTION_isSystemPackage, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 把一段文字分享给该包(ACTION_SEND text/plain,EXTRA_TEXT),启动到这块屏;返回值同 startApp,另有 5=该包没有收文字分享的页面;
      // 该包在主屏有任务时不启动、返回 1
      @Override public int startShare(int displayId, java.lang.String packageName, java.lang.String text) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(packageName);
          _data.writeString(text);
          boolean _status = mRemote.transact(Stub.TRANSACTION_startShare, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 从现在起盯着主屏 windowMs:这段时间里主屏最上面换了的任务都记下(见 mainArrivals);返回此刻主屏最上面的任务,没有为 -1。
      // Agent 每个动作之前调:App 不从自己在 Mika 屏上的页面、而是从后台打开另一个 App 时,系统把它放到主屏,Mika 据此认出、挪回来
      @Override public int watchMainScreen(int windowMs) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(windowMs);
          boolean _status = mRemote.transact(Stub.TRANSACTION_watchMainScreen, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // sinceUptimeMs(SystemClock.uptimeMillis)之后主屏冒到最上面的任务,先后排;字段见 MainScreenWatch.toBundle。出错为 null
      @Override public android.os.Bundle mainArrivals(long sinceUptimeMs) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeLong(sinceUptimeMs);
          boolean _status = mRemote.transact(Stub.TRANSACTION_mainArrivals, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 任务所属的用户(分身、工作资料是别的用户);任务不存在返回 -1
      @Override public int userOfTask(int taskId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(taskId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_userOfTask, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 在 Mika 自己的屏上按一根手指的一笔触摸:times[i] 毫秒(相对按下)时手指在 (xs[i], ys[i]);第一个点按下,最后一个点抬起。
      // 按时间逐个注入,注完才返回(至多约 10 秒);不是 Mika 的屏、参数不对或按下没注入成功返回 false
      @Override public boolean injectStroke(int displayId, int[] xs, int[] ys, long[] times) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeIntArray(xs);
          _data.writeIntArray(ys);
          _data.writeLongArray(times);
          boolean _status = mRemote.transact(Stub.TRANSACTION_injectStroke, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 系统动作(设闹钟、计时器、打开闹钟列表、打开预填的新日程,见 SystemIntents;别的 intent 一律不启动),启动到这块屏。
      // 先以 shell 身份启动;接手的页面要求 Mika 有的权限(如设闹钟)而 shell 没有时,改为发出 Mika 做好的 asMika(以 Mika 的身份启动、
      // 屏仍是这块)。返回值同 startView:5=没有页面接,6=不在放行之列;接手的 App 在主屏有任务时不启动、返回 1
      @Override public int startSystemAction(int displayId, android.content.Intent intent, android.app.PendingIntent asMika) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _Parcel.writeTypedObject(_data, intent, 0);
          _Parcel.writeTypedObject(_data, asMika, 0);
          boolean _status = mRemote.transact(Stub.TRANSACTION_startSystemAction, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 以 shell 身份跑一条设置用的命令(授权、无障碍列表等;和经已配对的无线调试跑一样),不限于某块屏;返回 exitCode 和 output。
      // 助手是电脑经 USB 起的、没配对过无线调试时,Mika 的这类命令只能经这里
      @Override public android.os.Bundle runCommand(java.lang.String command) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(command);
          boolean _status = mRemote.transact(Stub.TRANSACTION_runCommand, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // Mika 的进程被杀后助手要不要把它拉起来(RestoreWish.flags:1=拉起来 2=拉起来前写回无障碍服务)。
      // 助手读不到 Mika 的设置,只记最后交来的这一份;Mika 每次交接后和心愿变了时都交一次
      @Override public void setRestoreWish(int flags) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(flags);
          boolean _status = mRemote.transact(Stub.TRANSACTION_setRestoreWish, _data, _reply, 0);
          _reply.readException();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
      }
      // 能打开里面 App 的那几份别的用户(分身、工作资料一类;规则见 AppCopies):users=int[] 编号,summary=给诊断信息的一行
      // (编号、标记、类型、资料组,不含名字和装了什么);读不到用户为 null
      @Override public android.os.Bundle appCopyUsers() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_appCopyUsers, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 在另一份用户 userId 里打开该包,启动到这块屏;只认 appCopyUsers 列出的那几份,别的返回 8。返回值同 startApp / restartApp。
      // 主屏、Mika 另一块屏上的占用只看这一份(包名 + 用户):用户在主屏用着本来那份时不挡这一份,反过来也一样。
      // cold 时只结束这份用户里的进程,另一份不动;userId 是 Mika 自己的用户时等同 startApp / restartApp
      @Override public int startAppInUser(int displayId, java.lang.String packageName, int userId, boolean cold) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(packageName);
          _data.writeInt(userId);
          _data.writeInt(((cold)?(1):(0)));
          boolean _status = mRemote.transact(Stub.TRANSACTION_startAppInUser, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 该包在 userId 那份用户里的任务所在的 Mika 虚拟屏;不在 Mika 的任何一块屏上返回 -1
      @Override public int displayOfPackageInUser(java.lang.String packageName, int userId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeInt(userId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_displayOfPackageInUser, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 主屏设备准备,与虚拟屏按键白名单分开;凭据只经 Binder 传入,不经 shell 命令行。
      @Override public boolean wakeDevice() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_wakeDevice, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean dismissDeviceKeyguard() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_dismissDeviceKeyguard, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // clear=输入前要回删的已有字符数(空框为 0,避免在部分系统上空框 DEL 关掉密码页)
      @Override public boolean enterDeviceCredential(int kind, byte[] credential, int clear) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(kind);
          _data.writeByteArray(credential);
          _data.writeInt(clear);
          boolean _status = mRemote.transact(Stub.TRANSACTION_enterDeviceCredential, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 同 getAudioMode / setAudioMuted / setAudioMode,作用在 userId 那份用户里的那份(分身、工作资料);
      // userId 是 Mika 自己的用户时等同原来的几个。PLAY_AUDIO 按包 + 用户分开设,两份互不影响
      @Override public java.lang.String getAudioModeInUser(java.lang.String packageName, int userId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        java.lang.String _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeInt(userId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_getAudioModeInUser, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readString();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean setAudioMutedInUser(java.lang.String packageName, int userId, boolean muted) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeInt(userId);
          _data.writeInt(((muted)?(1):(0)));
          boolean _status = mRemote.transact(Stub.TRANSACTION_setAudioMutedInUser, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public boolean setAudioModeInUser(java.lang.String packageName, int userId, java.lang.String mode) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeInt(userId);
          _data.writeString(mode);
          boolean _status = mRemote.transact(Stub.TRANSACTION_setAudioModeInUser, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 该包(userId 那份)在主屏上有看得见的任务,即用户正在主屏用它;看不清主屏时返回 true
      @Override public boolean visibleOnMainScreen(java.lang.String packageName, int userId) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(packageName);
          _data.writeInt(userId);
          boolean _status = mRemote.transact(Stub.TRANSACTION_visibleOnMainScreen, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 任务结束:按规则处理这块屏上的 App(见 AppsAfterTask),再释放这块屏。留下的挪到主屏、排在最后面(不到用户眼前),
      // 正在出声的和 close 里的随屏关掉。keep / close 是模型标过的键(包名,另一份为 包名@用户)。
      // 返回 AppsAfterTask.KEY_* :kept=留下的键,closed=关掉的「键:原因」,note=挪不了时的一句原因(可为空)。不是 Mika 的屏为 null
      @Override public android.os.Bundle finishDisplay(int displayId, java.lang.String[] keep, java.lang.String[] close) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeStringArray(keep);
          _data.writeStringArray(close);
          boolean _status = mRemote.transact(Stub.TRANSACTION_finishDisplay, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 安全锁屏还停在通知/指纹页时,做一次定向给 SystemUI 的通用上滑;不含凭据。
      @Override public boolean revealDeviceCredential() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_revealDeviceCredential, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 只在 Mika 的虚拟屏、指定的最前面任务里,把可打印 ASCII 作为键盘事件输入;不发送控制字符
      // 0=未发送 1=全部事件已投递 2=投递不确定(可能只输入了前缀)
      @Override public int injectAsciiText(int displayId, int taskId, java.lang.String packageName, java.lang.String text) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeInt(taskId);
          _data.writeString(packageName);
          _data.writeString(text);
          boolean _status = mRemote.transact(Stub.TRANSACTION_injectAsciiText, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 对 SystemUI 做一次定向点击,用于生物识别优先锁屏页上「用密码解锁」这类回退按钮;不含凭据。
      @Override public boolean revealDeviceCredentialTap(int x, int y) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(x);
          _data.writeInt(y);
          boolean _status = mRemote.transact(Stub.TRANSACTION_revealDeviceCredentialTap, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 通话音频独立于通话控制。0=自动,1=直连运营商音频,2=Android PSTN 重定向。
      @Override public android.os.Bundle probeCallAudio(int mode) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(mode);
          boolean _status = mRemote.transact(Stub.TRANSACTION_probeCallAudio, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 仅 ACTIVE 运营商通话；owner 每通独立，死亡时停止。下行可读/上行可写的匿名管道均为单声道 PCM16LE。
      @Override public android.os.Bundle openCallAudio(int mode, android.os.IBinder owner) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(mode);
          _data.writeStrongBinder(owner);
          boolean _status = mRemote.transact(Stub.TRANSACTION_openCallAudio, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public void stopCallAudio(android.os.IBinder owner) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeStrongBinder(owner);
          boolean _status = mRemote.transact(Stub.TRANSACTION_stopCallAudio, _data, _reply, 0);
          _reply.readException();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
      }
      @Override public boolean flushCallAudio(android.os.IBinder owner) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeStrongBinder(owner);
          boolean _status = mRemote.transact(Stub.TRANSACTION_flushCallAudio, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      @Override public android.os.Bundle callAudioStats(android.os.IBinder owner) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeStrongBinder(owner);
          boolean _status = mRemote.transact(Stub.TRANSACTION_callAudioStats, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 当前用户的 /sdcard 或 /storage/emulated/<user> 绝对路径,按名称排序;首次 afterName=null,limit 为 1..128。
      // status=ok/not_found/denied/not_directory/invalid/io_error;成功时 names、types
      // (0=其他或链接 1=普通文件 2=目录)等长,next 非空时传给下一页;目录变化时不保证快照。
      @Override public android.os.Bundle listFiles(java.lang.String path, java.lang.String afterName, int limit) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(path);
          _data.writeString(afterName);
          _data.writeInt(limit);
          boolean _status = mRemote.transact(Stub.TRANSACTION_listFiles, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 只读打开普通文件;结果 status=ok/not_found/denied/not_file/invalid/io_error,
      // 成功时 fd 为 ParcelFileDescriptor,调用方负责关闭。路径按 shell 的权限访问。
      @Override public android.os.Bundle openFile(java.lang.String path) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(path);
          boolean _status = mRemote.transact(Stub.TRANSACTION_openFile, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 只读、有界搜索；返回 status、paths、visited、truncated 和可选 reason。
      @Override public android.os.Bundle searchFiles(java.lang.String path, java.lang.String name, java.lang.String extension, long modifiedAfter, long modifiedBefore, int maxDepth, int maxEntries, int timeoutMs) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeString(path);
          _data.writeString(name);
          _data.writeString(extension);
          _data.writeLong(modifiedAfter);
          _data.writeLong(modifiedBefore);
          _data.writeInt(maxDepth);
          _data.writeInt(maxEntries);
          _data.writeInt(timeoutMs);
          boolean _status = mRemote.transact(Stub.TRANSACTION_searchFiles, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // Replace the device-file bridge policy. Empty roots deny all access; protocol and revision are separate.
      @Override public android.os.Bundle setDeviceFilePolicy(int protocol, java.lang.String session, long revision, java.lang.String[] roots, boolean[] recursive) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        android.os.Bundle _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(protocol);
          _data.writeString(session);
          _data.writeLong(revision);
          _data.writeStringArray(roots);
          _data.writeBooleanArray(recursive);
          boolean _status = mRemote.transact(Stub.TRANSACTION_setDeviceFilePolicy, _data, _reply, 0);
          _reply.readException();
          _result = _Parcel.readTypedObject(_reply, android.os.Bundle.CREATOR);
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 把工作区里的一个文件分享给一个包:ACTION_SEND + EXTRA_STREAM,content URI 已授权可读;只打开分享页,不发出。
      @Override public int startShareFile(int displayId, java.lang.String packageName, java.lang.String uri, java.lang.String mime, java.lang.String text) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        int _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _data.writeString(packageName);
          _data.writeString(uri);
          _data.writeString(mime);
          _data.writeString(text);
          boolean _status = mRemote.transact(Stub.TRANSACTION_startShareFile, _data, _reply, 0);
          _reply.readException();
          _result = _reply.readInt();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 原地改变 Mika 虚拟屏尺寸并替换接收画面的 Surface，保留屏上的任务。
      @Override public boolean resizeDisplay(int displayId, android.view.Surface surface, int width, int height, int dpi) throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        boolean _result;
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          _data.writeInt(displayId);
          _Parcel.writeTypedObject(_data, surface, 0);
          _data.writeInt(width);
          _data.writeInt(height);
          _data.writeInt(dpi);
          boolean _status = mRemote.transact(Stub.TRANSACTION_resizeDisplay, _data, _reply, 0);
          _reply.readException();
          _result = (0!=_reply.readInt());
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
        return _result;
      }
      // 沿用早先定下的销毁事务号;AIDL 要求要么全部方法编号要么都不编号
      @Override public void destroy() throws android.os.RemoteException
      {
        android.os.Parcel _data = android.os.Parcel.obtain();
        android.os.Parcel _reply = android.os.Parcel.obtain();
        try {
          _data.writeInterfaceToken(DESCRIPTOR);
          boolean _status = mRemote.transact(Stub.TRANSACTION_destroy, _data, _reply, 0);
          _reply.readException();
        }
        finally {
          _reply.recycle();
          _data.recycle();
        }
      }
    }
    static final int TRANSACTION_createDisplay = (android.os.IBinder.FIRST_CALL_TRANSACTION + 1);
    static final int TRANSACTION_releaseDisplay = (android.os.IBinder.FIRST_CALL_TRANSACTION + 2);
    static final int TRANSACTION_startApp = (android.os.IBinder.FIRST_CALL_TRANSACTION + 3);
    static final int TRANSACTION_topTaskId = (android.os.IBinder.FIRST_CALL_TRANSACTION + 4);
    static final int TRANSACTION_moveTask = (android.os.IBinder.FIRST_CALL_TRANSACTION + 5);
    static final int TRANSACTION_injectKey = (android.os.IBinder.FIRST_CALL_TRANSACTION + 6);
    static final int TRANSACTION_injectTap = (android.os.IBinder.FIRST_CALL_TRANSACTION + 7);
    static final int TRANSACTION_setAudioMuted = (android.os.IBinder.FIRST_CALL_TRANSACTION + 8);
    static final int TRANSACTION_restartApp = (android.os.IBinder.FIRST_CALL_TRANSACTION + 9);
    static final int TRANSACTION_getAudioMode = (android.os.IBinder.FIRST_CALL_TRANSACTION + 10);
    static final int TRANSACTION_setAudioMode = (android.os.IBinder.FIRST_CALL_TRANSACTION + 11);
    static final int TRANSACTION_displayOfTask = (android.os.IBinder.FIRST_CALL_TRANSACTION + 12);
    static final int TRANSACTION_packageOfTask = (android.os.IBinder.FIRST_CALL_TRANSACTION + 13);
    static final int TRANSACTION_setClipText = (android.os.IBinder.FIRST_CALL_TRANSACTION + 14);
    static final int TRANSACTION_restoreClip = (android.os.IBinder.FIRST_CALL_TRANSACTION + 15);
    static final int TRANSACTION_startView = (android.os.IBinder.FIRST_CALL_TRANSACTION + 17);
    static final int TRANSACTION_displayOfPackage = (android.os.IBinder.FIRST_CALL_TRANSACTION + 18);
    static final int TRANSACTION_savedClipText = (android.os.IBinder.FIRST_CALL_TRANSACTION + 19);
    static final int TRANSACTION_restoreClipText = (android.os.IBinder.FIRST_CALL_TRANSACTION + 20);
    static final int TRANSACTION_identity = (android.os.IBinder.FIRST_CALL_TRANSACTION + 21);
    static final int TRANSACTION_releaseAll = (android.os.IBinder.FIRST_CALL_TRANSACTION + 22);
    static final int TRANSACTION_openDevtoolsSocket = (android.os.IBinder.FIRST_CALL_TRANSACTION + 23);
    static final int TRANSACTION_runSystemCommand = (android.os.IBinder.FIRST_CALL_TRANSACTION + 24);
    static final int TRANSACTION_topActivity = (android.os.IBinder.FIRST_CALL_TRANSACTION + 25);
    static final int TRANSACTION_injectCtrlKey = (android.os.IBinder.FIRST_CALL_TRANSACTION + 26);
    static final int TRANSACTION_listUsers = (android.os.IBinder.FIRST_CALL_TRANSACTION + 27);
    static final int TRANSACTION_listPackages = (android.os.IBinder.FIRST_CALL_TRANSACTION + 28);
    static final int TRANSACTION_isSystemPackage = (android.os.IBinder.FIRST_CALL_TRANSACTION + 29);
    static final int TRANSACTION_startShare = (android.os.IBinder.FIRST_CALL_TRANSACTION + 30);
    static final int TRANSACTION_watchMainScreen = (android.os.IBinder.FIRST_CALL_TRANSACTION + 31);
    static final int TRANSACTION_mainArrivals = (android.os.IBinder.FIRST_CALL_TRANSACTION + 32);
    static final int TRANSACTION_userOfTask = (android.os.IBinder.FIRST_CALL_TRANSACTION + 33);
    static final int TRANSACTION_injectStroke = (android.os.IBinder.FIRST_CALL_TRANSACTION + 34);
    static final int TRANSACTION_startSystemAction = (android.os.IBinder.FIRST_CALL_TRANSACTION + 35);
    static final int TRANSACTION_runCommand = (android.os.IBinder.FIRST_CALL_TRANSACTION + 36);
    static final int TRANSACTION_setRestoreWish = (android.os.IBinder.FIRST_CALL_TRANSACTION + 37);
    static final int TRANSACTION_appCopyUsers = (android.os.IBinder.FIRST_CALL_TRANSACTION + 38);
    static final int TRANSACTION_startAppInUser = (android.os.IBinder.FIRST_CALL_TRANSACTION + 39);
    static final int TRANSACTION_displayOfPackageInUser = (android.os.IBinder.FIRST_CALL_TRANSACTION + 40);
    static final int TRANSACTION_wakeDevice = (android.os.IBinder.FIRST_CALL_TRANSACTION + 41);
    static final int TRANSACTION_dismissDeviceKeyguard = (android.os.IBinder.FIRST_CALL_TRANSACTION + 42);
    static final int TRANSACTION_enterDeviceCredential = (android.os.IBinder.FIRST_CALL_TRANSACTION + 43);
    static final int TRANSACTION_getAudioModeInUser = (android.os.IBinder.FIRST_CALL_TRANSACTION + 44);
    static final int TRANSACTION_setAudioMutedInUser = (android.os.IBinder.FIRST_CALL_TRANSACTION + 45);
    static final int TRANSACTION_setAudioModeInUser = (android.os.IBinder.FIRST_CALL_TRANSACTION + 46);
    static final int TRANSACTION_visibleOnMainScreen = (android.os.IBinder.FIRST_CALL_TRANSACTION + 47);
    static final int TRANSACTION_finishDisplay = (android.os.IBinder.FIRST_CALL_TRANSACTION + 48);
    static final int TRANSACTION_revealDeviceCredential = (android.os.IBinder.FIRST_CALL_TRANSACTION + 49);
    static final int TRANSACTION_injectAsciiText = (android.os.IBinder.FIRST_CALL_TRANSACTION + 50);
    static final int TRANSACTION_revealDeviceCredentialTap = (android.os.IBinder.FIRST_CALL_TRANSACTION + 51);
    static final int TRANSACTION_probeCallAudio = (android.os.IBinder.FIRST_CALL_TRANSACTION + 52);
    static final int TRANSACTION_openCallAudio = (android.os.IBinder.FIRST_CALL_TRANSACTION + 53);
    static final int TRANSACTION_stopCallAudio = (android.os.IBinder.FIRST_CALL_TRANSACTION + 54);
    static final int TRANSACTION_flushCallAudio = (android.os.IBinder.FIRST_CALL_TRANSACTION + 55);
    static final int TRANSACTION_callAudioStats = (android.os.IBinder.FIRST_CALL_TRANSACTION + 56);
    static final int TRANSACTION_listFiles = (android.os.IBinder.FIRST_CALL_TRANSACTION + 57);
    static final int TRANSACTION_openFile = (android.os.IBinder.FIRST_CALL_TRANSACTION + 58);
    static final int TRANSACTION_searchFiles = (android.os.IBinder.FIRST_CALL_TRANSACTION + 59);
    static final int TRANSACTION_setDeviceFilePolicy = (android.os.IBinder.FIRST_CALL_TRANSACTION + 60);
    static final int TRANSACTION_startShareFile = (android.os.IBinder.FIRST_CALL_TRANSACTION + 61);
    static final int TRANSACTION_resizeDisplay = (android.os.IBinder.FIRST_CALL_TRANSACTION + 62);
    static final int TRANSACTION_destroy = (android.os.IBinder.FIRST_CALL_TRANSACTION + 16777114);
  }
  /** @hide */
  public static final java.lang.String DESCRIPTOR = "com.wangzan101.mika.shell.IMikaShell";
  public int createDisplay(android.view.Surface surface, int width, int height, int dpi) throws android.os.RemoteException;
  public void releaseDisplay(int displayId) throws android.os.RemoteException;
  // 0=已启动 1=用户正在主屏使用该 App(不启动,不打扰主屏) 2=没有可启动的入口 3=出错
  public int startApp(int displayId, java.lang.String packageName) throws android.os.RemoteException;
  public int topTaskId(int displayId) throws android.os.RemoteException;
  public boolean moveTask(int taskId, int displayId) throws android.os.RemoteException;
  public boolean injectKey(int displayId, int keyCode) throws android.os.RemoteException;
  public boolean injectTap(int displayId, int x, int y) throws android.os.RemoteException;
  public boolean setAudioMuted(java.lang.String packageName, boolean muted) throws android.os.RemoteException;
  // 冷启动:先结束该 App 的进程再启动;返回值同 startApp,用户正在主屏使用时不结束、返回 1;
  // App 在 Mika 的屏以外还有任务时不结束,改为普通启动并返回 4
  public int restartApp(int displayId, java.lang.String packageName) throws android.os.RemoteException;
  // 该包当前的 PLAY_AUDIO 模式(allow/ignore/default…);读不到返回 null
  public java.lang.String getAudioMode(java.lang.String packageName) throws android.os.RemoteException;
  // 把 PLAY_AUDIO 设回指定模式;用于 Mika 异常退出后按持久化记录恢复
  public boolean setAudioMode(java.lang.String packageName, java.lang.String mode) throws android.os.RemoteException;
  // 任务所在的屏;任务已不存在返回 -1
  public int displayOfTask(int taskId) throws android.os.RemoteException;
  // 任务最上面页面所属的包;任务不存在返回 null
  public java.lang.String packageOfTask(int taskId) throws android.os.RemoteException;
  // 以 shell 身份把剪贴板设成这段纯文字(不弹系统的「已复制」浮层),供粘贴到只认真实输入的编辑区。
  // 内容标为敏感(API 33+)。第一次设置前记下原剪贴板;读不到原剪贴板时不动它。返回 0=已设置 1=读不到原剪贴板(未改动) 2=出错
  public int setClipText(java.lang.String text) throws android.os.RemoteException;
  // 还原 setClipText 之前的剪贴板(原先为空则清空);已被用户换掉时不动并视为完成,此刻读不到则保留记录、返回 false 待下次再还原
  public boolean restoreClip() throws android.os.RemoteException;
  // 打开链接或安卓设置页(action 为空时按 VIEW 打开 uri;packageName 限定由哪个 App 打开)。
  // 返回值同 startApp,另有 5=没有 App 能打开 6=链接不允许;解析出的 App 在主屏有任务时不启动、返回 1
  public int startView(int displayId, java.lang.String action, java.lang.String uri, java.lang.String packageName) throws android.os.RemoteException;
  // 该包的任务所在的 Mika 虚拟屏(并行任务查冲突用);不在 Mika 的任何一块屏上返回 -1
  public int displayOfPackage(java.lang.String packageName) throws android.os.RemoteException;
  // setClipText 之前用户剪贴板的文字(原先为空或不是文字时为空串);没有待还原的返回 null。供 Mika 加密留底,进程被杀后还原
  public java.lang.String savedClipText() throws android.os.RemoteException;
  // 剪贴板仍是 Mika 放进去的 ours 时,换回用户原来的文字 original(空串则清空);已被用户换掉时不动
  // 已还原、用户已换掉或已不需要还原返回 true;此刻读不到或写入失败返回 false,调用方保留加密留底
  public boolean restoreClipText(java.lang.String original, java.lang.String ours) throws android.os.RemoteException;
  // 服务所在进程的 [uid, pid];Mika 收下内置助手的 Binder 前据此确认它就在来交接的那个进程里
  public int[] identity() throws android.os.RemoteException;
  // 撤掉 Mika 这次绑定留下的改动(还原剪贴板、解除静音、释放所有虚拟屏),进程不退出;内置助手解绑时用
  public void releaseAll() throws android.os.RemoteException;
  // 以 shell 身份连 Mika 自己 WebView 的调试套接字(抽象名 webview_devtools_remote_<pid>,pid 须是 Mika 的进程),
  // 把连好的套接字交回;名字不合规矩或连不上返回 null。Mika 自己直连被系统拦下时用
  public android.os.ParcelFileDescriptor openDevtoolsSocket(java.lang.String name) throws android.os.RemoteException;
  // 在本任务已建好的虚拟屏上下文中，以 shell 身份执行命令；返回 exitCode 和 output。
  public android.os.Bundle runSystemCommand(int displayId, java.lang.String command) throws android.os.RemoteException;
  // 当前虚拟屏最上面 Activity 的完整类名；没有任务时返回 null。
  public java.lang.String topActivity(int displayId) throws android.os.RemoteException;
  // 往这块屏发 Ctrl+键(只放行 A 全选、V 粘贴):0=按下未投递 1=完整按键已投递 2=可能只投递了一部分
  public int injectCtrlKey(int displayId, int keyCode) throws android.os.RemoteException;
  // `pm list users` 的原样输出;出错为 null
  public java.lang.String listUsers() throws android.os.RemoteException;
  // `pm list packages --user <userId>` 的原样输出;出错为 null
  public java.lang.String listPackages(int userId) throws android.os.RemoteException;
  // 该包是系统自带的(含更新过的系统 App);查不到返回 false
  public boolean isSystemPackage(java.lang.String packageName) throws android.os.RemoteException;
  // 把一段文字分享给该包(ACTION_SEND text/plain,EXTRA_TEXT),启动到这块屏;返回值同 startApp,另有 5=该包没有收文字分享的页面;
  // 该包在主屏有任务时不启动、返回 1
  public int startShare(int displayId, java.lang.String packageName, java.lang.String text) throws android.os.RemoteException;
  // 从现在起盯着主屏 windowMs:这段时间里主屏最上面换了的任务都记下(见 mainArrivals);返回此刻主屏最上面的任务,没有为 -1。
  // Agent 每个动作之前调:App 不从自己在 Mika 屏上的页面、而是从后台打开另一个 App 时,系统把它放到主屏,Mika 据此认出、挪回来
  public int watchMainScreen(int windowMs) throws android.os.RemoteException;
  // sinceUptimeMs(SystemClock.uptimeMillis)之后主屏冒到最上面的任务,先后排;字段见 MainScreenWatch.toBundle。出错为 null
  public android.os.Bundle mainArrivals(long sinceUptimeMs) throws android.os.RemoteException;
  // 任务所属的用户(分身、工作资料是别的用户);任务不存在返回 -1
  public int userOfTask(int taskId) throws android.os.RemoteException;
  // 在 Mika 自己的屏上按一根手指的一笔触摸:times[i] 毫秒(相对按下)时手指在 (xs[i], ys[i]);第一个点按下,最后一个点抬起。
  // 按时间逐个注入,注完才返回(至多约 10 秒);不是 Mika 的屏、参数不对或按下没注入成功返回 false
  public boolean injectStroke(int displayId, int[] xs, int[] ys, long[] times) throws android.os.RemoteException;
  // 系统动作(设闹钟、计时器、打开闹钟列表、打开预填的新日程,见 SystemIntents;别的 intent 一律不启动),启动到这块屏。
  // 先以 shell 身份启动;接手的页面要求 Mika 有的权限(如设闹钟)而 shell 没有时,改为发出 Mika 做好的 asMika(以 Mika 的身份启动、
  // 屏仍是这块)。返回值同 startView:5=没有页面接,6=不在放行之列;接手的 App 在主屏有任务时不启动、返回 1
  public int startSystemAction(int displayId, android.content.Intent intent, android.app.PendingIntent asMika) throws android.os.RemoteException;
  // 以 shell 身份跑一条设置用的命令(授权、无障碍列表等;和经已配对的无线调试跑一样),不限于某块屏;返回 exitCode 和 output。
  // 助手是电脑经 USB 起的、没配对过无线调试时,Mika 的这类命令只能经这里
  public android.os.Bundle runCommand(java.lang.String command) throws android.os.RemoteException;
  // Mika 的进程被杀后助手要不要把它拉起来(RestoreWish.flags:1=拉起来 2=拉起来前写回无障碍服务)。
  // 助手读不到 Mika 的设置,只记最后交来的这一份;Mika 每次交接后和心愿变了时都交一次
  public void setRestoreWish(int flags) throws android.os.RemoteException;
  // 能打开里面 App 的那几份别的用户(分身、工作资料一类;规则见 AppCopies):users=int[] 编号,summary=给诊断信息的一行
  // (编号、标记、类型、资料组,不含名字和装了什么);读不到用户为 null
  public android.os.Bundle appCopyUsers() throws android.os.RemoteException;
  // 在另一份用户 userId 里打开该包,启动到这块屏;只认 appCopyUsers 列出的那几份,别的返回 8。返回值同 startApp / restartApp。
  // 主屏、Mika 另一块屏上的占用只看这一份(包名 + 用户):用户在主屏用着本来那份时不挡这一份,反过来也一样。
  // cold 时只结束这份用户里的进程,另一份不动;userId 是 Mika 自己的用户时等同 startApp / restartApp
  public int startAppInUser(int displayId, java.lang.String packageName, int userId, boolean cold) throws android.os.RemoteException;
  // 该包在 userId 那份用户里的任务所在的 Mika 虚拟屏;不在 Mika 的任何一块屏上返回 -1
  public int displayOfPackageInUser(java.lang.String packageName, int userId) throws android.os.RemoteException;
  // 主屏设备准备,与虚拟屏按键白名单分开;凭据只经 Binder 传入,不经 shell 命令行。
  public boolean wakeDevice() throws android.os.RemoteException;
  public boolean dismissDeviceKeyguard() throws android.os.RemoteException;
  // clear=输入前要回删的已有字符数(空框为 0,避免在部分系统上空框 DEL 关掉密码页)
  public boolean enterDeviceCredential(int kind, byte[] credential, int clear) throws android.os.RemoteException;
  // 同 getAudioMode / setAudioMuted / setAudioMode,作用在 userId 那份用户里的那份(分身、工作资料);
  // userId 是 Mika 自己的用户时等同原来的几个。PLAY_AUDIO 按包 + 用户分开设,两份互不影响
  public java.lang.String getAudioModeInUser(java.lang.String packageName, int userId) throws android.os.RemoteException;
  public boolean setAudioMutedInUser(java.lang.String packageName, int userId, boolean muted) throws android.os.RemoteException;
  public boolean setAudioModeInUser(java.lang.String packageName, int userId, java.lang.String mode) throws android.os.RemoteException;
  // 该包(userId 那份)在主屏上有看得见的任务,即用户正在主屏用它;看不清主屏时返回 true
  public boolean visibleOnMainScreen(java.lang.String packageName, int userId) throws android.os.RemoteException;
  // 任务结束:按规则处理这块屏上的 App(见 AppsAfterTask),再释放这块屏。留下的挪到主屏、排在最后面(不到用户眼前),
  // 正在出声的和 close 里的随屏关掉。keep / close 是模型标过的键(包名,另一份为 包名@用户)。
  // 返回 AppsAfterTask.KEY_* :kept=留下的键,closed=关掉的「键:原因」,note=挪不了时的一句原因(可为空)。不是 Mika 的屏为 null
  public android.os.Bundle finishDisplay(int displayId, java.lang.String[] keep, java.lang.String[] close) throws android.os.RemoteException;
  // 安全锁屏还停在通知/指纹页时,做一次定向给 SystemUI 的通用上滑;不含凭据。
  public boolean revealDeviceCredential() throws android.os.RemoteException;
  // 只在 Mika 的虚拟屏、指定的最前面任务里,把可打印 ASCII 作为键盘事件输入;不发送控制字符
  // 0=未发送 1=全部事件已投递 2=投递不确定(可能只输入了前缀)
  public int injectAsciiText(int displayId, int taskId, java.lang.String packageName, java.lang.String text) throws android.os.RemoteException;
  // 对 SystemUI 做一次定向点击,用于生物识别优先锁屏页上「用密码解锁」这类回退按钮;不含凭据。
  public boolean revealDeviceCredentialTap(int x, int y) throws android.os.RemoteException;
  // 通话音频独立于通话控制。0=自动,1=直连运营商音频,2=Android PSTN 重定向。
  public android.os.Bundle probeCallAudio(int mode) throws android.os.RemoteException;
  // 仅 ACTIVE 运营商通话；owner 每通独立，死亡时停止。下行可读/上行可写的匿名管道均为单声道 PCM16LE。
  public android.os.Bundle openCallAudio(int mode, android.os.IBinder owner) throws android.os.RemoteException;
  public void stopCallAudio(android.os.IBinder owner) throws android.os.RemoteException;
  public boolean flushCallAudio(android.os.IBinder owner) throws android.os.RemoteException;
  public android.os.Bundle callAudioStats(android.os.IBinder owner) throws android.os.RemoteException;
  // 当前用户的 /sdcard 或 /storage/emulated/<user> 绝对路径,按名称排序;首次 afterName=null,limit 为 1..128。
  // status=ok/not_found/denied/not_directory/invalid/io_error;成功时 names、types
  // (0=其他或链接 1=普通文件 2=目录)等长,next 非空时传给下一页;目录变化时不保证快照。
  public android.os.Bundle listFiles(java.lang.String path, java.lang.String afterName, int limit) throws android.os.RemoteException;
  // 只读打开普通文件;结果 status=ok/not_found/denied/not_file/invalid/io_error,
  // 成功时 fd 为 ParcelFileDescriptor,调用方负责关闭。路径按 shell 的权限访问。
  public android.os.Bundle openFile(java.lang.String path) throws android.os.RemoteException;
  // 只读、有界搜索；返回 status、paths、visited、truncated 和可选 reason。
  public android.os.Bundle searchFiles(java.lang.String path, java.lang.String name, java.lang.String extension, long modifiedAfter, long modifiedBefore, int maxDepth, int maxEntries, int timeoutMs) throws android.os.RemoteException;
  // Replace the device-file bridge policy. Empty roots deny all access; protocol and revision are separate.
  public android.os.Bundle setDeviceFilePolicy(int protocol, java.lang.String session, long revision, java.lang.String[] roots, boolean[] recursive) throws android.os.RemoteException;
  // 把工作区里的一个文件分享给一个包:ACTION_SEND + EXTRA_STREAM,content URI 已授权可读;只打开分享页,不发出。
  public int startShareFile(int displayId, java.lang.String packageName, java.lang.String uri, java.lang.String mime, java.lang.String text) throws android.os.RemoteException;
  // 原地改变 Mika 虚拟屏尺寸并替换接收画面的 Surface，保留屏上的任务。
  public boolean resizeDisplay(int displayId, android.view.Surface surface, int width, int height, int dpi) throws android.os.RemoteException;
  // 沿用早先定下的销毁事务号;AIDL 要求要么全部方法编号要么都不编号
  public void destroy() throws android.os.RemoteException;
  /** @hide */
  static class _Parcel {
    static private <T> T readTypedObject(
        android.os.Parcel parcel,
        android.os.Parcelable.Creator<T> c) {
      if (parcel.readInt() != 0) {
          return c.createFromParcel(parcel);
      } else {
          return null;
      }
    }
    static private <T extends android.os.Parcelable> void writeTypedObject(
        android.os.Parcel parcel, T value, int parcelableFlags) {
      if (value != null) {
        parcel.writeInt(1);
        value.writeToParcel(parcel, parcelableFlags);
      } else {
        parcel.writeInt(0);
      }
    }
  }
}
