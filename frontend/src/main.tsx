import createCache from "@emotion/cache";
import { CacheProvider } from "@emotion/react";
import workbookCss from "@ironcalc/workbook/style.css?inline";
import { createTheme, ThemeProvider } from "@mui/material/styles";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import App from "./App.tsx";

// biome-ignore lint: we know the 'content' element exists in Nextcloud.
const content = document.getElementById("content")!;
const shadowContainer = content.attachShadow({ mode: "open" });
const shadowRoot = document.createElement("div");
shadowContainer.appendChild(shadowRoot);

const sheet = new CSSStyleSheet();
sheet.replaceSync(workbookCss);
// IronCalc sets the UI font to "Inter" without a fallback, and we don't ship
// Inter: fall back to Nextcloud's own font stack instead of the browser's serif.
const overrides = new CSSStyleSheet();
overrides.replaceSync(
  `.ic-root { --typography-font-family: "Inter", var(--font-face, sans-serif); }`,
);
shadowContainer.adoptedStyleSheets = [sheet, overrides];

const emotionCache = createCache({
  key: "ironcalc",
  container: shadowContainer,
  prepend: true,
});

const theme = createTheme({
  components: {
    MuiPopover: {
      defaultProps: {
        container: shadowRoot,
      },
    },
    MuiPopper: {
      defaultProps: {
        container: shadowRoot,
      },
    },
    MuiModal: {
      defaultProps: {
        container: shadowRoot,
      },
    },
  },
});

createRoot(shadowRoot).render(
  <CacheProvider value={emotionCache}>
    <ThemeProvider theme={theme}>
      <StrictMode>
        <App rootContainer={shadowRoot} />
      </StrictMode>
    </ThemeProvider>
  </CacheProvider>,
);
