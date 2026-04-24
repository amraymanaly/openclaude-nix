# openclaude-nix

Automatically-updated Nix flake packaging for [OpenClaude](https://github.com/Gitlawb/openclaude) — an open-source Claude Code alternative that works with OpenAI, Gemini, DeepSeek, Ollama, and 200+ other LLM backends.

Updates are checked hourly and merged automatically within ~30 minutes of a new npm release.

## Quick Start

```bash
# Run without installing
nix run github:amraymanaly78/openclaude-nix

# Install into your profile
nix profile install github:amraymanaly78/openclaude-nix
```

## Version Pinning

```bash
# Exact version (immutable)
nix run github:amraymanaly78/openclaude-nix?ref=v0.6.0

# Latest v0.x (moving)
nix run github:amraymanaly78/openclaude-nix?ref=v0

# Latest release (moving)
nix run github:amraymanaly78/openclaude-nix?ref=latest

# Main branch (fastest updates, moving)
nix run github:amraymanaly78/openclaude-nix
```

## NixOS / Home Manager

Add to your flake inputs:

```nix
inputs.openclaude-nix.url = "github:amraymanaly78/openclaude-nix";
```

Then use the overlay or package directly:

```nix
# As overlay
nixpkgs.overlays = [ inputs.openclaude-nix.overlays.default ];
environment.systemPackages = [ pkgs.openclaude ];

# Or directly
environment.systemPackages = [ inputs.openclaude-nix.packages.${system}.default ];
```

## Usage

```bash
# With Anthropic API
export ANTHROPIC_API_KEY="your-key"
openclaude

# With OpenAI
export OPENAI_API_KEY="your-key"
export OPENAI_MODEL="gpt-4o"
openclaude

# With Ollama (local models)
openclaude --provider ollama --model llama3
```

See the [OpenClaude documentation](https://github.com/Gitlawb/openclaude) for full configuration options.

## Binary Cache

Pre-built binaries are available via Cachix:

```bash
cachix use openclaude
```

## Why This Exists

- **Declarative:** Manage OpenClaude alongside the rest of your Nix configuration
- **Always fresh:** Hourly checks ensure you're never more than an hour behind npm
- **Version pinning:** Roll back or pin to any exact release
- **No npm globals:** Avoids npm global install pollution; OpenClaude won't disappear when Node.js updates
