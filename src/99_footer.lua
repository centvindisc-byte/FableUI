-- Published last, once every part of the library is defined.
ENV.FableLibrary = Library
ENV.Library = ENV.Library or Library
print("[FableUI] loaded v" .. Library.Version)
return Library
