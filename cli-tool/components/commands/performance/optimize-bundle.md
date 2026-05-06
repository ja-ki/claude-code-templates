---
allowed-tools: Read, Bash, Grep, Glob
argument-hint: [target-dir] | --webpack | --vite | --rollup | --esbuild
description: Analyze and optimize JavaScript/CSS bundle sizes using tree shaking, code splitting, and dependency pruning
---

# Optimize Bundle

Analyze and reduce bundle sizes for: **$ARGUMENTS**

## Instructions

1. **Measure current bundle**
   - Run the production build and capture total bundle size
   - Use `npx webpack-bundle-analyzer`, `npx vite-bundle-visualizer`, or `npx source-map-explorer` to visualize composition
   - Record baseline numbers: total size, per-chunk sizes, largest dependencies

2. **Identify quick wins**
   - List the top 10 largest modules by size
   - Flag duplicate packages (multiple versions of same library)
   - Spot side-effect imports that block tree shaking (e.g. `import 'lodash'` vs `import get from 'lodash/get'`)
   - Check for dev-only packages included in production bundles

3. **Tree shaking**
   - Verify `"sideEffects": false` (or specific list) in `package.json` for your own code
   - Switch any `require()` / CommonJS imports to ES module `import` syntax
   - Replace full-library imports with specific named imports
   - Enable `optimization.usedExports: true` (Webpack) or rely on Rollup/Vite defaults

4. **Code splitting**
   - Split at route boundaries using dynamic `import()`
   - Separate vendor chunk: libraries that change rarely go in a long-cached chunk
   - Lazy-load heavy components only needed on specific pages
   - Configure `build.rollupOptions.output.manualChunks` (Vite) or `optimization.splitChunks` (Webpack)

5. **Dependency pruning**
   - Run `npx depcheck` to find unused packages
   - Replace heavy libraries with lighter alternatives:
     - `moment` → `date-fns` or `dayjs`
     - `lodash` → native ES or `lodash-es` with named imports
     - `axios` → native `fetch`
   - Use `bundlephobia.com` to compare library weights before adding new ones

6. **Asset optimization**
   - Enable minification and `terser` dead-code removal for JS
   - Enable CSS minification (`cssnano`, Lightning CSS, or Vite's built-in)
   - Compress with Brotli/gzip at the CDN or server level
   - Convert images to WebP/AVIF; use `<picture>` with srcset

7. **Verify and document results**
   - Rebuild and compare new bundle sizes to baseline
   - Run a Lighthouse performance audit on the main entry page
   - Note the percentage reduction per chunk and overall
   - Commit changes with a `perf: reduce bundle` message
