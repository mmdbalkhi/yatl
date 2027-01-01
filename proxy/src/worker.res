type headers
type response
type request
type searchParams

type env = {
  @as("ALLOWED_ORIGIN") allowedOrigin: option<string>,
  @as("ALLOWED_TARGETS") allowedTargets: option<string>,
}

type fetchInit = {
  method: string,
  headers: headers,
  redirect: string,
  body?: Nullable.t<string>,
}

@new external makeHeaders: unit => headers = "Headers"
@new external makeHeadersFrom: headers => headers = "Headers"
@send external setHeader: (headers, string, string) => unit = "set"
@send external deleteHeader: (headers, string) => unit = "delete"
@send external entries: headers => array<(string, string)> = "entries"

@get external getMethod: request => string = "method"
@get external getUrl: request => string = "url"
@get external getHeaders: request => headers = "headers"
@send external getBodyText: request => promise<string> = "text"

type responseInit = {
  status: int,
  statusText?: string,
  headers: headers,
}

@new external makeResponse: (Nullable.t<string>, responseInit) => response = "Response"
@get external getStatus: response => int = "status"
@get external getStatusText: response => string = "statusText"
@get external getResHeaders: response => headers = "headers"
@send external getResText: response => promise<string> = "text"

@val external fetchUrl: (string, fetchInit) => promise<response> = "fetch"

type urlObj
@new external makeUrl: string => urlObj = "URL"
@get external getProtocol: urlObj => string = "protocol"
@get external getOrigin: urlObj => string = "origin"
@get external getPathname: urlObj => string = "pathname"
@get external getHref: urlObj => string = "href"
@get external getSearchParams: urlObj => searchParams = "searchParams"
@send external getParam: (searchParams, string) => Nullable.t<string> = "get"

let parseUrl = (raw: string): option<urlObj> =>
  try {
    Some(makeUrl(raw))
  } catch {
  | _ => None
  }

let isTargetAllowed = (target: urlObj, allowedPrefixes: array<string>): bool =>
  allowedPrefixes->Array.some(p =>
    switch parseUrl(p) {
    | None => false
    | Some(prefixUrl) =>
      if getProtocol(prefixUrl) !== "https:" || getOrigin(target) !== getOrigin(prefixUrl) {
        false
      } else {
        let targetPath = getPathname(target)
        let prefixPath = getPathname(prefixUrl)
        if prefixPath === "/" {
          true
        } else {
          let cleanPrefix = String.endsWith(prefixPath, "/")
            ? String.slice(prefixPath, ~start=0, ~end=String.length(prefixPath) - 1)
            : prefixPath
          targetPath === cleanPrefix ||
            String.startsWith(targetPath, cleanPrefix ++ "/")
        }
      }
    }
  )

let buildCorsHeaders = (origin: string): headers => {
  let h = makeHeaders()
  setHeader(h, "Access-Control-Allow-Origin", origin)
  setHeader(h, "Access-Control-Allow-Methods", "GET, HEAD, PUT, DELETE, OPTIONS, PROPFIND, MKCOL")
  setHeader(h, "Access-Control-Allow-Headers", "Authorization, Content-Type, Depth, If-Match, If-None-Match")
  setHeader(h, "Access-Control-Expose-Headers", "ETag")
  setHeader(h, "Vary", "Origin")
  h
}

let copyHeadersWithCors = (upstream: headers, cors: headers): headers => {
  let out = makeHeadersFrom(upstream)
  entries(cors)->Array.forEach(((k, v)) => setHeader(out, k, v))
  out
}

let handler = async (req: request, env: env): response => {
  let allowedOrigin = env.allowedOrigin->Option.getOr("https://www.mmdbalkhi.ir")
  let corsHeaders = buildCorsHeaders(allowedOrigin)
  let method = getMethod(req)

  if method === "OPTIONS" {
    makeResponse(Nullable.null, {status: 204, headers: corsHeaders})
  } else {
    let parsedReq = makeUrl(getUrl(req))
    let params = getSearchParams(parsedReq)
    switch getParam(params, "target")->Nullable.toOption {
    | None =>
      makeResponse(Nullable.make("Missing target parameter"), {status: 400, headers: corsHeaders})
    | Some(targetStr) =>
      let allowedPrefixes =
        env.allowedTargets
        ->Option.getOr("")
        ->String.split(",")
        ->Array.map(String.trim)
        ->Array.filter(s => String.length(s) > 0)

      switch parseUrl(targetStr) {
      | None =>
        makeResponse(Nullable.make("Invalid target URL"), {status: 400, headers: corsHeaders})
      | Some(targetUrl) =>
        if getProtocol(targetUrl) !== "https:" {
          makeResponse(
            Nullable.make("Only HTTPS targets are allowed"),
            {status: 400, headers: corsHeaders},
          )
        } else if !isTargetAllowed(targetUrl, allowedPrefixes) {
          makeResponse(
            Nullable.make("Target is not allowed"),
            {status: 403, headers: corsHeaders},
          )
        } else {
          let forwardHeaders = makeHeadersFrom(getHeaders(req))
          deleteHeader(forwardHeaders, "host")
          deleteHeader(forwardHeaders, "origin")
          deleteHeader(forwardHeaders, "referer")

          let init: fetchInit = if method === "GET" || method === "HEAD" {
            {method, headers: forwardHeaders, redirect: "manual"}
          } else {
            let body = await getBodyText(req)
            {method, headers: forwardHeaders, redirect: "manual", body: Nullable.make(body)}
          }

          let upstreamRes = await fetchUrl(getHref(targetUrl), init)
          let status = getStatus(upstreamRes)
          let mergedHeaders = copyHeadersWithCors(getResHeaders(upstreamRes), corsHeaders)
          let nullBodyStatus = status === 204 || status === 205 || status === 304
          let body = if nullBodyStatus {
            Nullable.null
          } else {
            Nullable.make(await getResText(upstreamRes))
          }

          makeResponse(
            body,
            {
              status,
              statusText: getStatusText(upstreamRes),
              headers: mergedHeaders,
            },
          )
        }
      }
    }
  }
}

let fetch = handler
let default = {"fetch": handler}
