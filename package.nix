{ lib
, stdenv
, buildNpmPackage
, fetchurl
, runCommand
, nodejs
, makeWrapper
, binName ? "openclaude"
}:

let
  version = "0.6.0";
  hash = "sha256-/OD5CUwK8AcdcALyzVzZYaE3JWbO9BZ+uQUzaN09pfM=";
  npmDepsHash = "sha256-AeqfoJ/ZL+CEBygt4kcFXK7XuCaWRNBu4EP1WVg8aXk=";

  # Inject our package-lock.json into the npm tarball, which lacks one.
  # buildNpmPackage requires both package.json and package-lock.json in src.
  src = runCommand "openclaude-${version}-src" { } ''
    mkdir -p $out
    tar -xzf ${fetchurl {
      url = "https://registry.npmjs.org/@gitlawb/openclaude/-/openclaude-${version}.tgz";
      inherit hash;
    }} -C $out --strip-components=1
    cp ${./package-lock.json} $out/package-lock.json
  '';
in
buildNpmPackage {
  pname = "openclaude";
  inherit version src;
  inherit npmDepsHash;

  # dist/cli.mjs is pre-built in the npm tarball — no build step needed.
  dontNpmBuild = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    # Preserve bin/ + dist/ structure: bin/openclaude resolves '../dist/cli.mjs'
    # Node.js module resolution finds node_modules/ in the same parent directory.
    mkdir -p $out/share/openclaude/bin $out/share/openclaude/dist $out/bin

    install -m755 bin/openclaude $out/share/openclaude/bin/openclaude
    install -m644 dist/cli.mjs $out/share/openclaude/dist/cli.mjs
    cp -r node_modules $out/share/openclaude/node_modules

    makeWrapper ${nodejs}/bin/node $out/bin/${binName} \
      --add-flags "$out/share/openclaude/bin/openclaude"

    runHook postInstall
  '';

  meta = with lib; {
    description = "OpenClaude - open-source Claude Code alternative supporting multiple LLM backends";
    homepage = "https://github.com/Gitlawb/openclaude";
    license = licenses.unfree;
    platforms = platforms.unix;
    mainProgram = binName;
  };
}
