// Bundle signing script tests: local identity resolution, trusted/untrusted
// selection, ad-hoc fallback only when the passed identity is not installed and
// not required, hard failure for a required or present-but-unusable identity,
// explicit ad-hoc override, and verification of a real ad-hoc signed bundle.

import Foundation

func registerSignBundleTests() {
    TestRunner.currentSuite = "SignBundle"

    let scriptURL = URL(fileURLWithPath: #file)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("tools/sign-bundle.sh")

    struct Fixture {
        let base: URL
        let bundle: URL
        let mockSecurity: URL
        let mockCodesign: URL
        let argsLog: URL

        func remove() { try? FileManager.default.removeItem(at: base) }
    }

    func makeFixture(securityOutput: String, failSecurity: Bool = false) throws -> Fixture {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("test-sign-bundle-\(UUID().uuidString)")
        let bundle = base.appendingPathComponent("CopyQmac.app")
        let macOSDir = bundle.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOSDir, withIntermediateDirectories: true)

        let mockSecurity = base.appendingPathComponent("mock-security.sh")
        let mockCodesign = base.appendingPathComponent("mock-codesign.sh")
        let argsLog = base.appendingPathComponent("codesign-args.txt")

        let securityScript: String
        if failSecurity {
            securityScript = """
            #!/usr/bin/env bash
            echo "security should not have been called" >&2
            exit 99
            """
        } else {
            securityScript = """
            #!/usr/bin/env bash
            cat <<'EOF'
            \(securityOutput)
            EOF
            """
        }
        try securityScript.write(to: mockSecurity, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mockSecurity.path)

        let codesignScript = """
        #!/usr/bin/env bash
        printf '%s\\n' "$@" > "\(argsLog.path)"
        """
        try codesignScript.write(to: mockCodesign, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mockCodesign.path)

        return Fixture(
            base: base,
            bundle: bundle,
            mockSecurity: mockSecurity,
            mockCodesign: mockCodesign,
            argsLog: argsLog
        )
    }

    func runSignScript(
        bundlePath: String,
        identityArg: String? = nil,
        envOverrides: [String: String]
    ) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        var args = [scriptURL.path, bundlePath]
        if let identityArg {
            args.append(identityArg)
        }
        process.arguments = args

        var env = ProcessInfo.processInfo.environment
        for (key, value) in envOverrides {
            env[key] = value
        }
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return (-1, "", "Failed to launch process: \(error)")
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        return (
            process.terminationStatus,
            String(data: outData, encoding: .utf8) ?? "",
            String(data: errData, encoding: .utf8) ?? ""
        )
    }

    TestRunner.add("uses matching untrusted local identity and ignores unrelated certs") {
        do {
            let output = """
            Policy: Code Signing
              Matching identities
              1) AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA "Other App Local Signing" (CSSMERR_TP_NOT_TRUSTED)
              2) 6666666666666666666666666666666666666666 "CopyQmac Local Code Signing" (CSSMERR_TP_NOT_TRUSTED)
                 2 identities found

              Valid identities only
                 0 valid identities found
            """
            let fixture = try makeFixture(securityOutput: output)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectEqual(result.exitCode, 0, "sign-bundle.sh should succeed: \(result.stderr)")
            let args = try String(contentsOf: fixture.argsLog, encoding: .utf8)
                .split(separator: "\n")
                .map(String.init)
            expectEqual(args, ["--force", "--sign", "6666666666666666666666666666666666666666", fixture.bundle.path], "must sign with resolved SHA-1")
            expect(result.stdout.contains("local identity \"CopyQmac Local Code Signing\""), "stdout must report local signing: \(result.stdout)")
            expect(!result.stdout.contains("ad-hoc"), "stdout must not mention ad-hoc when locally signed: \(result.stdout)")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("prefers trusted identity over untrusted and skips expired certs") {
        do {
            let output = """
            Policy: Code Signing
              Matching identities
              1) 1111111111111111111111111111111111111111 "CopyQmac Local Code Signing" (CSSMERR_TP_CERT_EXPIRED)
              2) 2222222222222222222222222222222222222222 "CopyQmac Local Code Signing" (CSSMERR_TP_NOT_TRUSTED)
              3) 3333333333333333333333333333333333333333 "CopyQmac Local Code Signing"
                 3 identities found

              Valid identities only
              1) 3333333333333333333333333333333333333333 "CopyQmac Local Code Signing"
                 1 valid identities found
            """
            let fixture = try makeFixture(securityOutput: output)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectEqual(result.exitCode, 0, "sign-bundle.sh should succeed")
            let args = try String(contentsOf: fixture.argsLog, encoding: .utf8)
                .split(separator: "\n")
                .map(String.init)
            expectEqual(args, ["--force", "--sign", "3333333333333333333333333333333333333333", fixture.bundle.path], "must prefer trusted cert")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("signs ad-hoc when the default identity is not installed") {
        do {
            let output = """
            Policy: Code Signing
              Matching identities
              1) 9999999999999999999999999999999999999999 "Unrelated Local Signing" (CSSMERR_TP_NOT_TRUSTED)
                 1 identities found

              Valid identities only
                 0 valid identities found
            """
            let fixture = try makeFixture(securityOutput: output)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectEqual(result.exitCode, 0, "sign-bundle.sh should fall back cleanly: \(result.stderr)")
            let args = try String(contentsOf: fixture.argsLog, encoding: .utf8)
                .split(separator: "\n")
                .map(String.init)
            expectEqual(args, ["--force", "--sign", "-", fixture.bundle.path], "must fall back to ad-hoc '-'")
            expect(result.stdout.contains("falling back to ad-hoc"), "stdout must report ad-hoc fallback: \(result.stdout)")
            expect(result.stdout.contains("(ad-hoc)"), "stdout must clearly say (ad-hoc): \(result.stdout)")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("fails instead of falling back when the default identity is expired") {
        do {
            let output = """
            Policy: Code Signing
              Matching identities
              1) 1111111111111111111111111111111111111111 "CopyQmac Local Code Signing" (CSSMERR_TP_CERT_EXPIRED)
                 1 identities found

              Valid identities only
                 0 valid identities found
            """
            let fixture = try makeFixture(securityOutput: output)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectNotEqual(result.exitCode, 0, "an unusable installed identity must fail the build")
            expect(result.stderr.contains("is not usable"), "stderr must explain the unusable identity: \(result.stderr)")
            expect(!FileManager.default.fileExists(atPath: fixture.argsLog.path), "codesign must not run at all")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("fails when an explicitly requested identity is not installed") {
        do {
            let fixture = try makeFixture(securityOutput: "")
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                    "CODESIGN_IDENTITY_REQUIRED": "1",
                ]
            )

            expectNotEqual(result.exitCode, 0, "a requested identity must not degrade to ad-hoc")
            expect(!FileManager.default.fileExists(atPath: fixture.argsLog.path), "codesign must not run at all")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("fails rather than signing ad-hoc when the keychain query fails") {
        do {
            let fixture = try makeFixture(securityOutput: "", failSecurity: true)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectNotEqual(result.exitCode, 0, "a failed keychain query is not an absent identity")
            expect(result.stderr.contains("find-identity"), "stderr must name the failed query: \(result.stderr)")
            expect(!FileManager.default.fileExists(atPath: fixture.argsLog.path), "codesign must not run at all")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("resolves a requested identity that differs only in case") {
        do {
            let output = """
            Policy: Code Signing
              Matching identities
              1) 4444444444444444444444444444444444444444 "CopyQmac Local Code Signing" (CSSMERR_TP_NOT_TRUSTED)
                 1 identities found

              Valid identities only
                 0 valid identities found
            """
            let fixture = try makeFixture(securityOutput: output)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "copyqmac local code signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectEqual(result.exitCode, 0, "keychain name matching is case-insensitive: \(result.stderr)")
            let args = try String(contentsOf: fixture.argsLog, encoding: .utf8)
                .split(separator: "\n")
                .map(String.init)
            expectEqual(args, ["--force", "--sign", "4444444444444444444444444444444444444444", fixture.bundle.path], "must sign with the resolved SHA-1")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("ignores a similarly named certificate and falls back to ad-hoc") {
        do {
            let output = """
            Policy: Code Signing
              Matching identities
              1) 5555555555555555555555555555555555555555 "CopyQmac Local Code Signing Old" (CSSMERR_TP_NOT_TRUSTED)
                 1 identities found

              Valid identities only
                 0 valid identities found
            """
            let fixture = try makeFixture(securityOutput: output)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "CopyQmac Local Code Signing",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectEqual(result.exitCode, 0, "a related but different certificate is not the requested one: \(result.stderr)")
            let args = try String(contentsOf: fixture.argsLog, encoding: .utf8)
                .split(separator: "\n")
                .map(String.init)
            expectEqual(args, ["--force", "--sign", "-", fixture.bundle.path], "must fall back to ad-hoc '-'")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("explicit '-' signs ad-hoc without querying keychain") {
        do {
            let fixture = try makeFixture(securityOutput: "", failSecurity: true)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "-",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectEqual(result.exitCode, 0, "ad-hoc override '-' should succeed: \(result.stderr)")
            let args = try String(contentsOf: fixture.argsLog, encoding: .utf8)
                .split(separator: "\n")
                .map(String.init)
            expectEqual(args, ["--force", "--sign", "-", fixture.bundle.path], "must sign ad-hoc without security lookup")
            expect(result.stdout.contains("(ad-hoc)"), "stdout must clearly say (ad-hoc): \(result.stdout)")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("rejects empty identity argument instead of signing ad-hoc") {
        do {
            let fixture = try makeFixture(securityOutput: "", failSecurity: true)
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "",
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectNotEqual(result.exitCode, 0, "empty identity argument must fail")
            expect(result.stderr.contains("cannot be empty"), "stderr must explain empty identity: \(result.stderr)")
            expect(!FileManager.default.fileExists(atPath: fixture.argsLog.path), "codesign must not run at all")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("fails when no identity argument is given instead of inventing one") {
        do {
            let fixture = try makeFixture(securityOutput: "")
            defer { fixture.remove() }

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                envOverrides: [
                    "SECURITY": fixture.mockSecurity.path,
                    "CODESIGN": fixture.mockCodesign.path,
                ]
            )

            expectNotEqual(result.exitCode, 0, "the identity argument is required")
            expect(result.stderr.contains("is required"), "stderr must explain the missing identity: \(result.stderr)")
            expect(!FileManager.default.fileExists(atPath: fixture.argsLog.path), "codesign must not run at all")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("real codesign ad-hoc signature passes strict verification") {
        do {
            let fixture = try makeFixture(securityOutput: "", failSecurity: true)
            defer { fixture.remove() }

            let execURL = fixture.bundle.appendingPathComponent("Contents/MacOS/Dummy")
            try "#!/bin/sh\necho ok\n".write(to: execURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execURL.path)

            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>CFBundleIdentifier</key><string>local.copyqmac.test-sign</string>
            <key>CFBundleExecutable</key><string>Dummy</string>
            <key>CFBundlePackageType</key><string>APPL</string>
            </dict></plist>
            """
            try plist.write(
                to: fixture.bundle.appendingPathComponent("Contents/Info.plist"),
                atomically: true,
                encoding: .utf8
            )

            let result = runSignScript(
                bundlePath: fixture.bundle.path,
                identityArg: "-",
                envOverrides: [:]
            )
            expectEqual(result.exitCode, 0, "real ad-hoc codesign should succeed: \(result.stderr)")

            let verify = Process()
            verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            verify.arguments = ["--verify", "--strict", fixture.bundle.path]
            try verify.run()
            verify.waitUntilExit()
            expectEqual(verify.terminationStatus, 0, "real codesign --verify --strict must pass")
        } catch {
            TestRunner.fail("test setup failed: \(error)")
        }
    }

    TestRunner.add("fails loudly when bundle directory is missing") {
        let missingPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-bundle-\(UUID().uuidString).app").path
        let result = runSignScript(
            bundlePath: missingPath,
            identityArg: "-",
            envOverrides: [:]
        )
        expectNotEqual(result.exitCode, 0, "missing bundle must fail")
        expect(result.stderr.contains("bundle directory not found"), "stderr must explain missing bundle: \(result.stderr)")
    }
}
