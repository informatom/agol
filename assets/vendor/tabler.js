// Tailwind plugin that makes "tabler-#{ICON}" classes available, e.g.
// "tabler-sun" (outline) or "tabler-sun-filled". Icons: https://tabler.io/icons
// Only the icons in use are vendored, in assets/vendor/tabler-icons/{outline,filled}
// (Tabler v3.50.0, MIT). Add one with `mix agol.icon NAME` (or `--filled`).
const plugin = require("tailwindcss/plugin")
const fs = require("fs")
const path = require("path")

module.exports = plugin(function({matchComponents, theme}) {
  let iconsDir = path.join(__dirname, "tabler-icons")
  let values = {}
  let icons = [
    ["", "outline"],
    ["-filled", "filled"]
  ]
  icons.forEach(([suffix, dir]) => {
    fs.readdirSync(path.join(iconsDir, dir)).filter(file => file.endsWith(".svg")).forEach(file => {
      let name = path.basename(file, ".svg") + suffix
      values[name] = {name, fullPath: path.join(iconsDir, dir, file)}
    })
  })
  matchComponents({
    "tabler": ({name, fullPath}) => {
      let content = fs.readFileSync(fullPath).toString().replace(/\r?\n|\r/g, "")
      content = encodeURIComponent(content)
      return {
        [`--tabler-${name}`]: `url('data:image/svg+xml;utf8,${content}')`,
        "-webkit-mask": `var(--tabler-${name})`,
        "mask": `var(--tabler-${name})`,
        "mask-repeat": "no-repeat",
        "mask-size": "100% 100%",
        "background-color": "currentColor",
        "vertical-align": "middle",
        "display": "inline-block",
        "width": theme("spacing.6"),
        "height": theme("spacing.6")
      }
    }
  }, {values})
})
