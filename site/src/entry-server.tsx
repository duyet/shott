import { renderToString } from "react-dom/server";

import { App } from "@/App";

export { routes, notFound, SITE_URL } from "@/routes";

export function render(path: string) {
  return renderToString(<App path={path} />);
}
