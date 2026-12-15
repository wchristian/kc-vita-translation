// The source of t/data/sample.dll, a small assembly for t/dll_us_heap.t. Its two strings end up
// in the #US heap; make_sample_dll.pl compiles it.
public static class Sample {
    public static string Greeting() { return "こんにちは"; }
    public static string Farewell() { return "Goodbye"; }
}
