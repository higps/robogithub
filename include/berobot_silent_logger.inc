#if defined _berobot_silent_logger_included
    #endinput
#endif
#define _berobot_silent_logger_included

// Keep existing diagnostic call sites without loading or initializing SM-Logger.
enum
{
    SML_FILE = 1
}

stock void SMLoggerInit(const char[][] tags, int size, int channels, int outputs)
{
}

stock void SMLogTag(int channel, const char[] format, any ...)
{
}
