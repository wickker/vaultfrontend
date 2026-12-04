import { appendFileSync } from 'node:fs'

export default {
  plugins: [
    {
      name: 'log-requests',
      configurePreviewServer(server) {
        server.middlewares.use((req, _res, next) => {
          appendFileSync(
            process.env.PWA_REQUEST_LOG,
            `${new Date().toISOString()} ${req.method} ${req.url}\n`
          )
          next()
        })
      },
    },
  ],
}
