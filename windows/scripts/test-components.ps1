param([switch]$Ipc,[string]$Corpus,[switch]$Live,[string]$TypingImage)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$vswhere="${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if(!$vs){throw 'VS 2022 C++ Build Tools required'}
$out=Join-Path $root 'windows/build/tests';New-Item -ItemType Directory -Path $out -Force | Out-Null
$source=Join-Path $root 'windows/tests';$include=Join-Path $root 'windows/native/include'
$cmd="@echo off`r`ncall `"$vs/VC/Auxiliary/Build/vcvars64.bat`"`r`ncd /d `"$out`"`r`n"
$names=@('composition_test','text_range_test','shortcuts_test','stream_pipe_test','pipe_reconnect_test','migration_test');if($Ipc){$names+=@('ipc_test','ai_pipe_test','raw_key_test')};if($Corpus){$names+='corpus_ipc_test'};if($Live){$names+='live_pipeline_test'}
if($TypingImage){
    $TypingImage=(Resolve-Path -LiteralPath $TypingImage).Path
    $names+=@('typing_test','learner_test','handler_test','ios_typing_test')
    # handler_test and ios_typing_test link the packaged rime.dll; the others load it by path.
    $cmd+="set PATH=$TypingImage;%PATH%`r`n"
}
foreach($name in $names){
    $options='/D_WIN32_WINNT=0x0A00'
    $libraries=if($name -in @('ipc_test','corpus_ipc_test','live_pipeline_test','raw_key_test','pipe_reconnect_test')){" `"$root/windows/native/msbuild/Release/x64/WeaselIPC.lib`""}else{''}
    $linked='';$sources="`"$source/$name.cpp`"";$object="$out/$name.obj"
    if($name -eq 'learner_test'){$options+=' /O2'}
    if($name -eq 'handler_test'){
        $options="/O2 /DUNICODE /D_UNICODE /DNDEBUG /DVERSION_MAJOR=0 /DVERSION_MINOR=0 /DVERSION_PATCH=0 /DPRODUCT_VERSION=0.0.0 /DFILE_VERSION=0.0.0 /I`"$root/.tools/windows-atl/include`""
        $libraries=" `"$root/windows/native/msbuild/Release/x64/WeaselUI.lib`""
        $linked=" /LTCG /LIBPATH:`"$root/.tools/windows-atl/lib/x64`" /LIBPATH:`"$root/windows/native/lib64`" rime.lib imm32.lib usp10.lib d2d1.lib dwrite.lib d3d11.lib dxgi.lib dcomp.lib shcore.lib gdi32.lib oleaut32.lib shlwapi.lib comctl32.lib"
    }
    if($name -eq 'ios_typing_test'){
        $crime="$root/ios/Packages/OCRime/Sources/CRime"
        $options="/O2 /I`"$crime/include`" /I`"$crime/private`"";$sources+=" `"$crime/typing.cpp`"";$object="$out/"
        $linked=" /LIBPATH:`"$root/windows/native/lib64`" rime.lib"
    }
    $cmd+="cl /nologo /utf-8 /EHsc /std:c++17 /MT $options /I`"$include`" /I`"$root/android/app/src/main/jni/boost`" $sources$libraries /Fe`"$out/$name.exe`" /Fo`"$object`" /link /LIBPATH:`"$root/.tools/boost-win64/lib`" user32.lib advapi32.lib shell32.lib ole32.lib$linked`r`nif errorlevel 1 exit /b 1`r`n"
    $arg=if($name -eq 'corpus_ipc_test'){'"'+[IO.Path]::GetFullPath($Corpus)+'"'}elseif($name -in @('typing_test','learner_test','handler_test','ios_typing_test')){'"'+$TypingImage+'"'}else{''}
    $cmd+="`"$out/$name.exe`" $arg`r`nif errorlevel 1 exit /b 1`r`n"
}
# -Ipc requires the local OrangeCell server and broker with cloud AI disabled.
$file=Join-Path $out 'components.cmd';[IO.File]::WriteAllText($file,$cmd,[Text.UTF8Encoding]::new($false));& $file
if($LASTEXITCODE){throw 'Native component test failed'}
