#!/usr/bin/env python
import os
import shutil
import subprocess

if os.environ.get("VCINSTALLDIR") and os.environ.get("INCLUDE") and os.environ.get("LIB"):
    env = Environment(tools=["default"], PLATFORM="", ENV=os.environ.copy(), MSVC_USE_SCRIPT=False)
    env = SConscript("godot-cpp/SConstruct", exports="env")
else:
    env = SConscript("godot-cpp/SConstruct")

if env.get("is_msvc") and not env.get("MSVS_VERSION"):
    env["MSVS_VERSION"] = "14.3"
    env["MSVC_VERSION"] = "14.3"

if env.get("is_msvc"):
    def chunked_msvc_ar(target, source, env):
        out_lib = str(target[0])
        os.makedirs(os.path.dirname(out_lib) or ".", exist_ok=True)
        if os.path.exists(out_lib):
            os.remove(out_lib)
        objs = [str(s) for s in source]
        chunk_size = 250
        rsp_dir = os.path.join("build", "{}_{}".format(env["platform"], env["target"]))
        os.makedirs(rsp_dir, exist_ok=True)
        rsp_path = os.path.join(rsp_dir, "ar_chunk.rsp")
        for idx in range(0, len(objs), chunk_size):
            chunk = objs[idx : idx + chunk_size]
            lines = ["/nologo", '/OUT:"{}"'.format(out_lib)]
            if idx > 0:
                lines.append('"{}"'.format(out_lib))
            for obj in chunk:
                lines.append('"{}"'.format(obj))
            with open(rsp_path, "w", encoding="utf-8") as f:
                f.write("\n".join(lines) + "\n")
            lib_exe = shutil.which("lib", path=env["ENV"].get("PATH", "")) or "lib"
            res = subprocess.run([lib_exe, "@{}".format(rsp_path)], env=env["ENV"])
            if res.returncode != 0:
                return res.returncode
        try:
            os.remove(rsp_path)
        except OSError:
            pass
        return 0

    env["ARCOM"] = Action(chunked_msvc_ar, "Linking Static Library $TARGET ...")

env.Append(CPPPATH=["src/"])

build_dir = "build/{}_{}".format(env["platform"], env["target"])
VariantDir(build_dir, "src", duplicate=0)

sources = [
    os.path.join(build_dir, os.path.basename(str(src)))
    for src in Glob("src/*.cpp")
]

if env["platform"] == "windows" and not env.get("use_mingw", False):
    os.makedirs(build_dir, exist_ok=True)
    gdignore_path = os.path.join("build", ".gdignore")
    if not os.path.exists(gdignore_path):
        open(gdignore_path, "a").close()
    implib_path = os.path.join(build_dir, "libmathmatic{}.lib".format(env["suffix"]))
    env.Append(LINKFLAGS=["/IMPLIB:{}".format(implib_path)])

library = env.SharedLibrary(
    "bin/libmathmatic{}{}".format(env["suffix"], env["SHLIBSUFFIX"]),
    source=sources,
)

Default(library)
