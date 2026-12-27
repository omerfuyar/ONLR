-- A part of the editor's test (DESIGN 16), which runs beside the others on a copy of this sample of its own: see editortest.lua.
-- The Android build (DESIGN 14.3), with stand-ins for love-android, the JDK and the Android SDK, which are scripts of a POSIX shell, so
-- this part runs on Linux only.
local help = dofile("editorhelp.lua")
local exporthelp = dofile("exporthelp.lua")
local read, check = help.read, help.check

local function androidTest(test)
  -- in full, as Gradle and the SDK's tools get it
  local server = help.full(test, exporthelp.serverFolder(test))
  -- love-android's source and LÖVE's: a stand-in project, whose Gradle wrapper the stand-in JDK's java runs below, so the test
  -- checks how the editor fills the project and runs Gradle, without Android's tools (DESIGN 14.3, 16)
  os.execute("cd " .. server .. " && mkdir -p la/love-android-x/app/src/embed/assets la/love-android-x/love/src/jni"
    .. " la/love-x/src && echo 'apply' > la/love-android-x/app/build.gradle && touch la/love-android-x/app/src/embed/assets/.gitkeep"
    .. " && echo 'int main;' > la/love-x/src/love.cpp"
    .. " && printf 'app.name=LOVE\\napp.application_id=org.love2d.android\\n\\n# No need to modify anything past this line!\\nandroid.useAndroidX=true\\n'"
    .. " > la/love-android-x/gradle.properties"
    .. " && for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do mkdir -p la/love-android-x/app/src/main/res/drawable-$d"
    .. " && echo love > la/love-android-x/app/src/main/res/drawable-$d/love.png; done"
    .. " && mkdir -p la/love-android-x/gradle/wrapper && echo wrapper > la/love-android-x/gradle/wrapper/gradle-wrapper.jar && "
    .. "(cd la && tar -czf ../love-android.tar.gz love-android-x && tar -czf ../love-source.tar.gz love-x)")
  local stopServer = exporthelp.serve(test, server, {
    android = {
      { name = "love-android", url = "love-android.tar.gz", size = 1, inside = "love-android-x/", into = "" },
      { name = "LÖVE", url = "love-source.tar.gz", size = 1, inside = "love-x/", into = "love/src/jni/love/" },
    },
  })
  test.call("onlr.setSetting", "exportFolder", "out")
  -- the Android build (DESIGN 14.3): a stand-in JDK 17 and Android SDK with its NDK, which the settings name. The build needs
  -- love-android, which it does not download by itself; its button downloads it, and the build fills it with the game and runs
  -- its Gradle wrapper with the JDK's java, with JAVA_HOME and ANDROID_SDK_ROOT. The package id is filled once from the manifest's id, which Android takes
  os.execute("cd " .. server .. " && mkdir -p jdk/bin sdk/platform-tools sdk/ndk/25.2.9519653 && echo 'JAVA_VERSION=\"17.0.9\"' > jdk/release"
    .. " && touch sdk/ndk/25.2.9519653/source.properties")
  -- the key's tools, stand-ins that write what they were given: keytool makes a key that holds its password and checks it,
  -- jarsigner and apksigner add a line that names the key and the password, and zipalign one of its own. The password comes in
  -- ONLR_KEY_PASSWORD, never on the command line (DESIGN 14.3). The build tools 9.0.0 are older than 34.0.0, whose tools sign
  do
    local function tool(path, text)
      local script = assert(io.open(server .. path, "wb"))
      script:write("#!/bin/sh\n" .. text)
      script:close()
      os.execute("chmod +x " .. server .. path)
    end
    os.execute("mkdir -p " .. server .. "sdk/build-tools/34.0.0/lib " .. server .. "sdk/build-tools/9.0.0/lib " .. server .. "keys"
      .. " && touch " .. server .. "sdk/build-tools/34.0.0/lib/apksigner.jar " .. server .. "sdk/build-tools/9.0.0/lib/apksigner.jar")
    -- the JDK's java runs Gradle's wrapper, each of whose tasks writes its own output, as love-android's Gradle does, with what it
    -- was given; and apksigner's jar, which adds a line that names the key and the password; the build tools 9.0.0's jar fails
    tool("jdk/bin/java", 'case "$*" in\n'
      .. '  *GradleWrapperMain*) for a; do task=$a; done\n'
      .. '    [ -f gradle/wrapper/gradle-wrapper.jar ] || { echo "no wrapper here"; exit 1; }\n'
      .. '    case $task in\n'
      .. '      assembleEmbedNoRecordDebug) out=app/build/outputs/apk/embedNoRecord/debug/app-embed-noRecord-debug.apk ;;\n'
      .. '      bundleEmbedRecordRelease) out=app/build/outputs/bundle/embedRecordRelease/app-embed-record-release.aab ;;\n'
      .. '      assembleEmbedNoRecordRelease) out=app/build/outputs/apk/embedNoRecord/release/app-embed-noRecord-release-unsigned.apk ;;\n'
      .. '      *) echo "no task $task"; exit 1 ;;\n    esac\n'
      .. '    mkdir -p "$(dirname "$out")"\n    echo "> Task :app:$task"\n'
      .. '    { echo "task $task"; echo "java $JAVA_HOME"; echo "sdk $ANDROID_SDK_ROOT"; cat gradle.properties;'
      .. ' ls app/src/embed/assets; cksum < app/src/main/res/drawable-xxxhdpi/love.png; } > "$out"\n'
      .. '    echo "BUILD SUCCESSFUL" ;;\n'
      .. '  */9.0.0/lib/apksigner.jar*) exit 1 ;;\n'
      .. '  *"-jar "*/lib/apksigner.jar*) for a; do case $prev in --out) out=$a ;; --ks-key-alias) alias=$a ;; esac; prev=$a; input=$a; done\n'
      .. '    { cat "$input"; echo "apksigned by $alias with $ONLR_KEY_PASSWORD"; } > "$out" ;;\n'
      .. '  *) echo "java was given: $*"; exit 1 ;;\nesac\n')
    tool("jdk/bin/keytool", 'case "$*" in *--*) echo "a password on the command line"; exit 1 ;; esac\n'
      .. 'for a; do case $prev in -keystore) ks=$a ;; -dname) dn=$a ;; esac; prev=$a; done\n'
      .. 'case "$*" in *-genkeypair*) echo "key $ONLR_KEY_PASSWORD $dn" > "$ks"; exit 0 ;; esac\n'
      .. 'grep -q "^key $ONLR_KEY_PASSWORD " "$ks" || { echo "keytool error: password was incorrect"; exit 1; }\n'
      .. 'printf "Alias name: upload\\nCreation date: today\\nEntry type: PrivateKeyEntry\\n"\n')
    tool("jdk/bin/jarsigner", 'for a; do case $prev in -signedjar) out=$a ;; esac; prev=$a; input=$alias; alias=$a; done\n'
      .. '{ cat "$input"; echo "jarsigned by $alias with $ONLR_KEY_PASSWORD"; } > "$out"\n')
    tool("sdk/build-tools/34.0.0/zipalign", 'for a; do input=$out; out=$a; done\n{ cat "$input"; echo aligned; } > "$out"\n')
    tool("sdk/build-tools/9.0.0/zipalign", "exit 1\n")
  end
  test.setSetting("onlr.jdk", server .. "jdk")
  test.setSetting("onlr.androidSdk", server .. "sdk")
  -- the Export panel tells when a build ends
  test.call("onlr.showExport")
  test.wait(0.2)
  test.call("onlr.exportAndroid")
  exporthelp.finish(test)
  check(read("out/Editor-android.apk") == "" and read(server .. "log.txt") == "",
    "an Android build without love-android downloads nothing")
  test.call("onlr.downloadAndroid")
  local androidSource = os.getenv("XDG_DATA_HOME") .. "/OpenECS/tools/io.github.omerfuyar.ONLR/data/android/11.5a/love-android/"
  check(help.waitUntil(test, function()
    return read(androidSource .. "app/build.gradle") ~= "" and read(androidSource .. "love/src/jni/love/src/love.cpp") ~= ""
  end, 60), "love-android downloads, with LÖVE's source as its submodule")
  -- the project settings' Phone faces and Window icon
  test.call("onlr.setManifest", "orientation", "any")
  test.call("onlr.setManifest", "window.icon", "images/coin.png")
  -- the sample's manifest holds a comment, so a save asks first: Return chooses Replace, as the user would
  test.key("Ctrl+S")
  test.wait(0.3)
  if test.dialog() then
    test.key("Return")
    test.wait(0.3)
  end
  -- a phone runs shaders as GLSL ES: the sample's fade.glsl fails as it, so the build is refused; with 1.0, it is made (DESIGN 6.7)
  test.call("onlr.exportAndroid")
  local refused = tostring(exporthelp.finish(test).status)
  check(read("out/Editor-android.apk") == "" and refused:find("fade.glsl", 1, true), "a shader that fails as GLSL ES refuses the Android build: " .. refused)
  local fade = read("fade.glsl")
  help.write("fade.glsl", (fade:gsub("float one = 1;", "float one = 1.0;")))
  -- the preview checks the new shader once the editor saw it change on disk, which a busy computer tells later
  for _ = 1, 10 do
    help.settle(test)
    test.call("onlr.exportAndroid")
    exporthelp.finish(test)
    if read("out/Editor-android.apk") ~= "" then
      break
    end
  end
  local apk = read("out/Editor-android.apk")
  check(apk:find("task assembleEmbedNoRecordDebug", 1, true) and apk:find("java " .. server .. "jdk\n", 1, true)
    and apk:find("sdk " .. server .. "sdk\n", 1, true), "Gradle builds the debug .apk with the JDK and the SDK:\n" .. apk)
  check(apk:find("app.name_byte_array=69,100,105,116,111,114\n", 1, true) and apk:find("app.application_id=org.onlr.samples.editor\n", 1, true)
    and apk:find("app.orientation=fullUser\n", 1, true) and apk:find("app.version_code=100\n", 1, true)
    and apk:find("app.version_name=0.1.0\n", 1, true) and apk:find("# No need to modify anything past this line!", 1, true)
    and not apk:find("app.name=", 1, true), "gradle.properties holds the game's name, id, side and version:\n" .. apk)
  -- the stand-in's icon is the text love, whose cksum is 931631873 5: the build writes the window's icon in its place
  check(apk:find("game.love", 1, true) and not apk:find("931631873 5", 1, true), "the .love file is in the assets, and the icon is the window's")
  check(read("manifest.lua"):find('packageId = "org.onlr.samples.editor"', 1, true), "the first Android export keeps the package id")
  check(read("out/Editor.love") == "", "a build leaves only its own file, not the .love file that it is made from")
  -- the builds for the stores (DESIGN 14.3): a key that keytool makes, an .aab for Google Play of the variant that records the
  -- microphone, which the game's settings ask for, signed with jarsigner, and a release .apk aligned and signed with apksigner
  do
    -- the file shows before its program ends, after which the next build may start
    local function waitFor(path)
      exporthelp.finish(test, path)
      return read(path)
    end
    test.call("onlr.makeAndroidKey", server .. "keys/short", "Ann", "five5")
    exporthelp.finish(test)
    check(read(server .. "keys/short.jks") == "", "a key's password needs 6 characters or more")
    test.call("onlr.makeAndroidKey", server .. "keys/upload", 'Ann, "Studio"', "secret1")
    check(waitFor(server .. "keys/upload.jks") == 'key secret1 CN=Ann\\, \\"Studio\\"\n',
      "Make a key makes a .jks, whose certificate names the author:\n" .. read(server .. "keys/upload.jks"))
    test.call("onlr.makeAndroidKey", server .. "keys/upload.jks", "Bob", "secret2")
    exporthelp.finish(test)
    check(read(server .. "keys/upload.jks"):find("secret1", 1, true), "a key is never written over")
    test.call("onlr.setManifest", "audio.mic", true)
    test.call("onlr.setSetting", "androidBuild", "play")
    test.call("onlr.exportAndroidSigned", "wrong1")
    exporthelp.finish(test)
    check(read("out/Editor-android.aab") == "", "a wrong password builds nothing")
    test.call("onlr.exportAndroidSigned", "secret1")
    local aab = waitFor("out/Editor-android.aab")
    check(aab:find("task bundleEmbedRecordRelease", 1, true) and aab:find("jarsigned by upload with secret1", 1, true),
      "the .aab records the microphone and is signed with the key:\n" .. aab)
    test.call("onlr.setManifest", "audio.mic", nil)
    test.call("onlr.setSetting", "androidBuild", "store")
    test.call("onlr.exportAndroidSigned", "secret1")
    local release = waitFor("out/Editor-android-release.apk")
    check(release:find("task assembleEmbedNoRecordRelease", 1, true) and release:find("aligned\napksigned by upload with secret1", 1, true),
      "the release .apk is aligned, then signed with the newest build tools:\n" .. release)
    test.call("onlr.setSetting", "androidBuild", nil)
    test.call("onlr.setSetting", "androidKey", nil)
  end
  help.write("fade.glsl", fade)
  test.call("onlr.setManifest", "orientation", nil)
  test.call("onlr.setManifest", "window.icon", nil)
  test.call("onlr.setManifest", "android", nil)
  help.save(test)
  test.setSetting("onlr.jdk", nil)
  test.setSetting("onlr.androidSdk", nil)
  stopServer()
end

return {
  preset = "../../../../preset.lua",
  files = { "manifest.lua" },
  run = function(test)
    help.ready(test)
    androidTest(test)
    help.noFault(test)
  end,
}
