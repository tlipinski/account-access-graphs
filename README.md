# Account access graphs

A tool to see how your accounts depend on each other: what opens each
account, what an attacker gets into, and what locks you out.

You build a graph of your accounts, passwords and devices from blocks on a
web page, which draws and analyses it as you go. The page is a single file
that needs no server, and it sends and stores nothing.

- [`web-app/`](web-app/README.md): the page, and how to build it
- [`haskell/`](haskell/README.md): the analysis, the file format and the
  example graphs
- [`MIGRATION.md`](MIGRATION.md): how the page replaced the original Java
  front end

The method, and the original tool, come from Sven Hammann's doctoral thesis
"Secure, Private, and Personal: Advancing Digital Identity" (ETH Zurich).
Licensed under the Apache License 2.0, see [`LICENSE`](LICENSE).
