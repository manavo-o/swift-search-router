# Omnibox routing example

This small Swift executable demonstrates the decision a browser makes after it identifies an address-bar submission as a search. It prints the destination without sending a query anywhere.

Run these commands from this directory with Swift 5.9 or newer.

```sh
swift run Omnibox "explain monads"                    # web
swift run Omnibox --automatic "explain monads"        # assistant
swift run Omnibox --automatic "can opener"            # web
swift run Omnibox --automatic --web "explain monads"  # web
```

In a browser, read the automatic routing preference from settings and the web override from the current submission. Keep URLs, commands, and explicit navigation choices outside this function.

## Acknowledgments

Thanks to the [Swift Search Router](https://github.com/manavo-o/swift-search-router) contributors for the on-device classifier that routes searches between the web and an AI assistant.
