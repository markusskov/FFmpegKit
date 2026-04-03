//
//  BuildSmbclient.swift
//
//
//  Created by kintan on 12/26/23.
//

import Foundation

///
/// https://github.com/xbmc/xbmc/blob/8d852242b8fed6fc99132c5428e1c703970f7201/tools/depends/target/samba-gplv3/Makefile
class BuildSmbclient: BaseBuild {
    private var hostToolsBuildURL: URL {
        URL.currentDirectory + [library.rawValue, "host-tools", "build"]
    }

    private var hostToolsBinURL: URL {
        URL.currentDirectory + [library.rawValue, "host-tools", "bin"]
    }

    init() {
        super.init(library: .libsmbclient)
        try! bootstrapHostToolsIfNeeded()
    }

    override func wafPath() -> String {
        "buildtools/bin/waf"
    }

    override func cFlags(platform: PlatformType, arch: ArchType) -> [String] {
        var cFlags = super.cFlags(platform: platform, arch: arch)
        cFlags.append("-Wno-error=implicit-function-declaration")
        return cFlags
    }

    override func environment(platform: PlatformType, arch: ArchType) -> [String: String] {
        var env = super.environment(platform: platform, arch: arch)
        env["PATH"] = "\(hostToolsBinURL.path):\(env["PATH"] ?? ""):\((directoryURL + "buildtools/bin").path)"
        env["PYTHONHASHSEED"] = "1"
        env["WAF_MAKE"] = "1"
        return env
    }

    override func wafBuildArg() -> [String] {
        ["--targets=smbclient"]
    }

    override func wafInstallArg() -> [String] {
        ["--targets=smbclient"]
    }

    override func build(platform: PlatformType, arch: ArchType, buildURL: URL) throws {
        try? _ = Utility.launch(path: "/usr/bin/make", arguments: ["clean"], currentDirectoryURL: buildURL)
        try? _ = Utility.launch(path: "/usr/bin/make", arguments: ["distclean"], currentDirectoryURL: buildURL)
        let environ = environment(platform: platform, arch: arch)
        let waf = (directoryURL + wafPath()).path
        let wafOutput = "--out=\(buildURL.path)"
        try Utility.launch(path: waf, arguments: [wafOutput, "configure"] + arguments(platform: platform, arch: arch), currentDirectoryURL: directoryURL, environment: environ)
        try installGeneratedHeimdalHeaderLinks(buildURL: buildURL)
        var wafArguments = [wafOutput]
        wafArguments.append(contentsOf: wafBuildArg())
        try Utility.launch(path: waf, arguments: wafArguments, currentDirectoryURL: directoryURL, environment: environ)
        wafArguments = [wafOutput, "install"]
        wafArguments.append(contentsOf: wafInstallArg())
        try Utility.launch(path: waf, arguments: wafArguments, currentDirectoryURL: directoryURL, environment: environ)
        try FileManager.default.copyItem(at: buildURL + "default/source3/libsmb/libsmbclient.a", to: thinDir(platform: platform, arch: arch) + "lib/libsmbclient.a")
    }

    override func arguments(platform: PlatformType, arch: ArchType) -> [String] {
        var arg = sharedArguments()
        arg.append("--host=\(platform.host(arch: arch))")
        arg.append("--prefix=\(thinDir(platform: platform, arch: arch).path)")
        arg.append("--cross-compile")
        arg.append("--cross-answers=cross-answers.txt")
        return arg
    }

    private func sharedArguments() -> [String] {
        [
            "--without-cluster-support",
            "--disable-rpath",
            "--without-ldap",
            "--without-pam",
            "--enable-fhs",
            "--without-winbind",
            "--without-ads",
            "--disable-avahi",
            "--disable-cups",
            "--without-gettext",
            "--without-ad-dc",
            "--without-acl-support",
            "--without-utmp",
            "--disable-iprint",
            "--nopyc",
            "--nopyo",
            "--disable-python",
            "--disable-symbol-versions",
            "--without-json",
            "--without-libarchive",
            "--without-regedit",
            "--without-lttng",
            "--without-gpgme",
            "--disable-cephfs",
            "--disable-glusterfs",
            "--without-syslog",
            "--without-quotas",
            "--bundled-libraries=ALL",
            "--with-static-modules=!vfs_snapper,ALL",
            "--nonshared-binary=smbtorture,smbd/smbd,client/smbclient",
            "--builtin-libraries=!smbclient,!smbd_base,!smbstatus,ALL",
        ]
    }

    private func bootstrapHostToolsIfNeeded() throws {
        let fileManager = FileManager.default
        let compileEtURL = hostToolsBinURL + "compile_et"
        let asn1CompileURL = hostToolsBinURL + "asn1_compile"
        if fileManager.isExecutableFile(atPath: compileEtURL.path),
           fileManager.isExecutableFile(atPath: asn1CompileURL.path)
        {
            return
        }

        try? fileManager.removeItem(at: hostToolsBuildURL)
        try fileManager.createDirectory(at: hostToolsBuildURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: hostToolsBinURL, withIntermediateDirectories: true)

        let waf = (directoryURL + wafPath()).path
        let wafOutput = "--out=\(hostToolsBuildURL.path)"
        let buildEnvironment = [
            "PATH": "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:\((directoryURL + "buildtools/bin").path)",
            "PYTHONHASHSEED": "1",
            "WAF_MAKE": "1",
            "FFMPEGKIT_HOST_TOOLS_ONLY": "1",
        ]

        try Utility.launch(path: waf, arguments: [wafOutput, "configure"] + sharedArguments(), currentDirectoryURL: directoryURL, environment: buildEnvironment)
        try Utility.launch(path: waf, arguments: [wafOutput, "--targets=compile_et,asn1_compile"], currentDirectoryURL: directoryURL, environment: buildEnvironment)

        for (source, destination) in [
            (hostToolsBuildURL + "default/source4/heimdal_build/compile_et", compileEtURL),
            (hostToolsBuildURL + "default/source4/heimdal_build/asn1_compile", asn1CompileURL),
        ] {
            try? fileManager.removeItem(at: destination)
            try fileManager.copyItem(at: source, to: destination)
        }
    }

    private func installGeneratedHeimdalHeaderLinks(buildURL: URL) throws {
        let fileManager = FileManager.default
        let generatedLibURL = buildURL + "default/source4/heimdal/lib"
        let generatedSource4URL = buildURL + "default/source4"
        let linkRoots = [
            buildURL + "default/source3/source4/heimdal/lib",
            buildURL + "default/source3/param/source4/heimdal/lib",
            buildURL + "default/source3/librpc/source4/heimdal/lib",
            buildURL + "default/source3/libsmb/source4/heimdal/lib",
        ]
        for linkRoot in linkRoots {
            try fileManager.createDirectory(at: linkRoot, withIntermediateDirectories: true)
            for component in ["asn1", "com_err", "hx509", "krb5", "wind"] {
                let destination = linkRoot + component
                try? fileManager.removeItem(at: destination)
                try fileManager.createSymbolicLink(at: destination, withDestinationURL: generatedLibURL + component)
            }
        }

        let sourceAliases = [
            directoryURL + "source3/source4",
            directoryURL + "source3/param/source4",
            directoryURL + "source3/librpc/source4",
            directoryURL + "source3/libsmb/source4",
        ]
        for alias in sourceAliases {
            try? fileManager.removeItem(at: alias)
            try fileManager.createSymbolicLink(at: alias, withDestinationURL: generatedSource4URL)
        }
    }
}

class BuildReadline: BaseBuild {
    init() {
        super.init(library: .readline)
    }

    // readline 只是在编译的时候需要用到。外面不需要用到
    override func frameworks() throws -> [String] {
        []
    }

    override func arguments(platform: PlatformType, arch: ArchType) -> [String] {
        [
            "--enable-static",
            "--disable-shared",
            "--host=\(platform.host(arch: arch))",
            "--prefix=\(thinDir(platform: platform, arch: arch).path)",
        ]
    }
}

class BuildGmp: BaseBuild {
    init() {
        super.init(library: .gmp)
        if Utility.shell("which makeinfo") == nil {
            Utility.shell("brew install texinfo")
        }
    }

    override func arguments(platform: PlatformType, arch: ArchType) -> [String] {
        [
            "--disable-maintainer-mode",
            "--disable-assembly",
            "--with-pic",
            "--enable-static",
            "--disable-shared",
            "--disable-fast-install",
            "--host=\(platform.host(arch: arch))",
            "--prefix=\(thinDir(platform: platform, arch: arch).path)",
        ]
    }
}

class BuildNettle: BaseBuild {
    init() {
        if Utility.shell("which autoconf") == nil {
            Utility.shell("brew install autoconf")
        }
        super.init(library: .nettle)
    }

    override func flagsDependencelibrarys() -> [Library] {
        [.gmp]
    }

    override func arguments(platform: PlatformType, arch: ArchType) -> [String] {
        [
            "--disable-assembler",
            "--disable-openssl",
            "--disable-gcov",
            "--disable-documentation",
            "--enable-pic",
            "--enable-static",
            "--disable-shared",
            "--disable-dependency-tracking",
            "--host=\(platform.host(arch: arch))",
            "--prefix=\(thinDir(platform: platform, arch: arch).path)",
//                arch == .arm64 || arch == .arm64e ? "--enable-arm-neon" : "--enable-x86-aesni",
        ]
    }

    override func frameworks() throws -> [String] {
        [library.rawValue, "hogweed"]
    }
}

class BuildGnutls: BaseBuild {
    init() {
        if Utility.shell("which automake") == nil {
            Utility.shell("brew install automake")
        }
        if Utility.shell("which gtkdocize") == nil {
            Utility.shell("brew install gtk-doc")
        }
        if Utility.shell("which wget") == nil {
            Utility.shell("brew install wget")
        }
        if Utility.shell("brew list bison") == nil {
            Utility.shell("brew install bison")
        }
        if Utility.shell("which glibtoolize") == nil {
            Utility.shell("brew install libtool")
        }
        if Utility.shell("which asn1Parser") == nil {
            Utility.shell("brew install libtasn1")
        }
        super.init(library: .gnutls)
        let configurePath = directoryURL + "configure.ac"
        if let data = FileManager.default.contents(atPath: configurePath.path), var str = String(data: data, encoding: .utf8) {
            str = str.replacingOccurrences(of: """
            m4_ifdef([AM_GNU_GETTEXT_REQUIRE_VERSION],[
            AM_GNU_GETTEXT_REQUIRE_VERSION([0.19])
            ])
            """, with: "")
            try! str.write(toFile: configurePath.path, atomically: true, encoding: .utf8)
        }
    }

    override func flagsDependencelibrarys() -> [Library] {
        [.gmp, .nettle]
    }

    override func environment(platform: PlatformType, arch: ArchType) -> [String: String] {
        var env = super.environment(platform: platform, arch: arch)
        // 需要bison的版本大于2.4,系统自带的/usr/bin/bison是 2.3
        env["PATH"] = "/usr/local/opt/bison/bin:/opt/homebrew/opt/bison/bin:" + (env["PATH"] ?? "")
        return env
    }

    override func configure(buildURL: URL, environ: [String: String], platform: PlatformType, arch: ArchType) throws {
        try super.configure(buildURL: buildURL, environ: environ, platform: platform, arch: arch)
        let path = directoryURL + "lib/accelerated/aarch64/Makefile.in"
        if let data = FileManager.default.contents(atPath: path.path), var str = String(data: data, encoding: .utf8) {
            str = str.replacingOccurrences(of: "AM_CCASFLAGS =", with: "#AM_CCASFLAGS=")
            try! str.write(toFile: path.path, atomically: true, encoding: .utf8)
        }
    }

    override func arguments(platform: PlatformType, arch: ArchType) -> [String] {
        [
            "--with-included-libtasn1",
            "--with-included-unistring",
            "--without-brotli",
            "--without-idn",
            "--without-p11-kit",
            "--without-zlib",
            "--without-zstd",
            "--enable-hardware-acceleration",
            "--disable-openssl-compatibility",
            "--disable-code-coverage",
            "--disable-doc",
            "--disable-maintainer-mode",
            "--disable-manpages",
            "--disable-nls",
            "--disable-rpath",
//                "--disable-tests",
            "--disable-tools",
            "--disable-full-test-suite",
            "--with-pic",
            "--enable-static",
            "--disable-shared",
            "--disable-fast-install",
            "--disable-dependency-tracking",
            "--host=\(platform.host(arch: arch))",
            "--prefix=\(thinDir(platform: platform, arch: arch).path)",
        ]
    }
}
