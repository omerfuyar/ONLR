// ONLR's build script. ONLR has no C code to compile: it puts the engine and the packages into the samples, starts the editor and runs the tests.
// Compile it once, and it compiles itself again when this file changes: cc shuild.c -o shuild && ./shuild
// It has no SHUC_ENABLE_INCREMENTAL or SHUC_COMPILE_DATABASE, which OpenECS's shuild.c has: they choose how modules compile, and ONLR compiles none.
#define SHU_IMPLEMENTATION
#include "dependencies/shuild/shuild.h"

#include <time.h>

#if !SHUM_HOST_WINDOWS
#include <fcntl.h>
#endif

#pragma region Setup

/// @brief What the build does, in groups, as OpenECS's shuild.c keeps it.
static struct
{
    // what the command line chooses
    struct
    {
        const char *openecs;  // the folder of OpenECS's build
        const char *love;     // LÖVE's executable
        const char *compiler; // compiles this file again when it changes
        SHUFlagList editor;   // start the editor, on the project's folder it names, if any
        const char *project;  // that folder, or NULL
        bool install;         // add the editor to the system's launcher
        bool uninstall;       // remove it from the system's launcher
        const char *desktop;  // --install or --uninstall, which OpenECS is run with for those, or NULL
        SHUFlagList tests;    // run the tests of the samples it names, or of every sample
        const char *jobs;     // how many tests run at once
        bool help;            // print the help, and do nothing
    } FLAGS;

    // the samples' tests, in the order they are printed: those that ran, those that failed, and whether the editor's tests were left out
    struct
    {
        struct Test *list;
        int count;
        int capacity;
        int jobs; // how many run at once
        int run;
        int failed;
        bool skipped;
    } TESTS;
} CONFIG = {.FLAGS = {.openecs = "OpenECS/", .compiler = SHUM_HOST_WINDOWS || SHUM_HOST_MACOS ? "clang" : "gcc", .jobs = "0"}};

// the flags, which shuild reads and prints the help of, as OpenECS's shuild.c does
static const SHUFlag FLAGS[] = {
    SHU_FLAG_LIST("-e", "--editor", "PROJECT", &CONFIG.FLAGS.editor, "Then start the editor, on a project's folder if one is named: a full path, or one from this folder."),
    SHU_FLAG_SWITCH("-i", "--install", &CONFIG.FLAGS.install, "Add the editor to the system's launcher."),
    SHU_FLAG_SWITCH("-u", "--uninstall", &CONFIG.FLAGS.uninstall, "Remove it from the system's launcher."),
    SHU_FLAG_LIST("-t", "--test", "SAMPLE", &CONFIG.FLAGS.tests,
                  "Then run the tests of the samples named, such as gallery, or all samples. Prints pass or FAIL for each."),
    SHU_FLAG_STRING("-j", "--jobs", "N", &CONFIG.FLAGS.jobs,
                    "How many tests run at once, up to 64; 0 runs as many as the computer has processors. (default 0)"),
    SHU_FLAG_STRING("-o", "--openecs", "FOLDER", &CONFIG.FLAGS.openecs, "The folder of OpenECS's build: a full path, or one from this folder. (default 'OpenECS/')"),
    SHU_FLAG_STRING("-l", "--love", "PROGRAM", &CONFIG.FLAGS.love, "LÖVE 11.5's executable command or path, or LOVE env var. (default 'love')"),
    SHU_FLAG_STRING("-c", "--compiler", "CC", &CONFIG.FLAGS.compiler, "The compiler that compiles this file again when it changes. (default 'gcc' on Linux, 'clang' on Windows)"),
    SHU_FLAG_SWITCH("-h", "--help", &CONFIG.FLAGS.help, "Show this help message."),
};

/// @brief The packages that a sample holds beside the engine, by the sample's name.
static const char *const SAMPLE_PACKAGES[][2] = {{"coinrun", "bump"}, {"physics", "physics"}, {"animation", "anim8"}, {"particles", "particles"}, {"tilemap", "bump"}, {"tilemap", "physics"}, {"tweens", "flux"}, {"tweens", "tick"}, {"input", "baton"}, {"effects", "moonshine"}, {"audio", "audio"}, {"interface", "suit"}, {"lights", "shadows"}, {"save", "binser"}, {"language", "smiti18n"}, {"statemachine", "statemachine"}, {"paths", "astar"}, {"gallery", "bump"}, {"gallery", "physics"}, {"gallery", "anim8"}, {"gallery", "particles"}, {"gallery", "flux"}, {"gallery", "tick"}, {"gallery", "baton"}, {"gallery", "moonshine"}, {"gallery", "audio"}, {"gallery", "suit"}, {"gallery", "shadows"}, {"gallery", "binser"}, {"gallery", "smiti18n"}, {"gallery", "statemachine"}, {"gallery", "astar"}, {"editor", "moonshine"}};

#pragma endregion Setup

#pragma region Declarations

static void CheckArguments(void);
static void PutPackages(const char *path, SHUFileType type, void *data);
static void RunTests(void);
static void RunEditor(void);
static void RunDesktop(void);

#pragma endregion Declarations

#pragma region Main

int main(int argc, char **argv)
{
    SHU_FlagsRead(FLAGS, argc, argv);
    SHU_CompilerConfigureTry(CONFIG.FLAGS.compiler);

    // a changed shuild.c is compiled again and run with the same arguments, so a bad argument is reported after it, by the new program
    SHU_UtilAutomate(argc, argv);

    // what the help says of the script, before its flags
    if (CONFIG.FLAGS.help)
    {
        printf("Puts the engine and the packages into every sample so they are usable with LOVE: " SHUM_LOG_COMMAND("love samples/gallery") "\n\n");
        SHU_FlagsPrintHelp(FLAGS);
        return 0;
    }

    SHU_FlagsCheck(FLAGS);
    CheckArguments();

    SHU_UtilListDirectory("samples/", false, PutPackages, NULL);

    if (CONFIG.FLAGS.tests.given)
    {
        RunTests();
    }

    if (CONFIG.FLAGS.desktop != NULL)
    {
        RunDesktop();
    }

    if (CONFIG.FLAGS.editor.given)
    {
        RunEditor();
    }

    return 0;
}

#pragma endregion Main

#pragma region Arguments

/// @brief Gives a folder's path with a slash at its end, as the paths that are joined to it need.
static const char *AsFolder(const char *folder)
{
    return folder[0] != '\0' && folder[strlen(folder) - 1] == '/' ? folder : SHU_UtilFormat("%s/", folder);
}

/// @brief Checks what the flags cannot check alone, and fills what they leave: the editor's one project, the launcher's flag, the samples that -t names,
/// OpenECS's folder and LÖVE.
static void CheckArguments(void)
{
    if (CONFIG.FLAGS.editor.count > 1)
    {
        SHU_UtilFail("The editor opens one project, not also " SHUM_LOG_VALUE("%s"), CONFIG.FLAGS.editor.values[1]);
    }

    CONFIG.FLAGS.project = CONFIG.FLAGS.editor.count == 1 ? CONFIG.FLAGS.editor.values[0] : NULL;

    if (CONFIG.FLAGS.install && CONFIG.FLAGS.uninstall)
    {
        SHU_UtilFail(SHUM_LOG_COMMAND("--install") " and " SHUM_LOG_COMMAND("--uninstall") " cannot run together.");
    }

    CONFIG.FLAGS.desktop = CONFIG.FLAGS.install ? "--install" : CONFIG.FLAGS.uninstall ? "--uninstall"
                                                                                       : NULL;

    for (int i = 0; i < CONFIG.FLAGS.tests.count; i++)
    {
        if (SHU_UtilFileExists(SHU_UtilFormat("samples/%s/", CONFIG.FLAGS.tests.values[i])) != SHUFileType_Directory)
        {
            SHU_UtilFail("No sample is named: " SHUM_LOG_VALUE("%s"), CONFIG.FLAGS.tests.values[i]);
        }
    }

    CONFIG.FLAGS.openecs = AsFolder(CONFIG.FLAGS.openecs);

    // 0, the default, is the number of processors; Windows waits for 64 processes at most
    char *end = NULL;
    long jobs = strtol(CONFIG.FLAGS.jobs, &end, 10);

    if (*end != '\0' || jobs < 0 || jobs > 64)
    {
        SHU_UtilFail("-j takes a number from 0 to 64, not " SHUM_LOG_VALUE("%s"), CONFIG.FLAGS.jobs);
    }

    if (jobs == 0)
    {
#if SHUM_HOST_WINDOWS
        SYSTEM_INFO info = {0};
        GetSystemInfo(&info);
        jobs = (long)info.dwNumberOfProcessors;
#else
        jobs = sysconf(_SC_NPROCESSORS_ONLN);
#endif
    }

    CONFIG.TESTS.jobs = (int)SHUMax(1L, SHUMin(jobs, 64L));

    if (CONFIG.FLAGS.love == NULL)
    {
        const char *named = getenv("LOVE");
        CONFIG.FLAGS.love = named != NULL && named[0] != '\0' ? named : "love";
    }
}

#pragma endregion Arguments

#pragma region Packages

/// @brief Makes a folder a copy of another: what it held is deleted first.
static void CopyFolder(const char *from, const char *to)
{
    SHU_UtilDeleteFile(to);
    SHU_UtilCopyFile(from, to);
}

/// @brief Gives a sample its packages in packages/, as a project holds them: the engine, the packages that SAMPLE_PACKAGES names for it,
/// and the tests' helper. git ignores the copies.
static void PutPackages(const char *path, SHUFileType type, void *data)
{
    (void)data;

    if (type != SHUFileType_Directory)
    {
        return;
    }

    char *packages = SHU_UtilFormat("%spackages/", path);
    CopyFolder("packages/onlr/", SHU_UtilFormat("%sonlr/", packages));
    SHU_UtilCopyFile("samples/check.lua", packages);

    // the sample's name is its folder's, which ends with / or, on Windows, with a backslash
    usz end = strlen(path);

    while (end > 0 && (path[end - 1] == '/' || path[end - 1] == '\\'))
    {
        end--;
    }

    usz start = end;

    while (start > 0 && path[start - 1] != '/' && path[start - 1] != '\\')
    {
        start--;
    }

    char *name = SHU_UtilFormat("%.*s", (int)(end - start), path + start);

    for (usz i = 0; i < sizeof(SAMPLE_PACKAGES) / sizeof(SAMPLE_PACKAGES[0]); i++)
    {
        if (!strcmp(name, SAMPLE_PACKAGES[i][0]))
        {
            CopyFolder(SHU_UtilFormat("packages/%s/", SAMPLE_PACKAGES[i][1]), SHU_UtilFormat("%s%s/", packages, SAMPLE_PACKAGES[i][1]));
        }
    }

    // the editor's reader of annotations, which no project holds, beside the tests' helper of the sample that tests it (DESIGN 14.1, 16)
    if (!strcmp(name, "graphs"))
    {
        SHU_UtilCopyFile("plugins/onlr/annotations.lua", packages);
    }
}

#pragma endregion Packages

#pragma region Editor

/// @brief Gives the path of OpenECS's executable, or NULL if OpenECS's release is not in its folder.
static const char *OpenECS(void)
{
    char *program = SHU_UtilFormat("%sOpenECS%s", CONFIG.FLAGS.openecs, SHUM_HOST_WINDOWS ? ".exe" : "");
    return SHU_UtilFileExists(program) == SHUFileType_Regular ? SHU_UtilGetPath(program) : NULL;
}

static void RunEditor(void)
{
    const char *openecs = OpenECS();

    if (openecs == NULL)
    {
        SHU_UtilFail("OpenECS's release is not in " SHUM_LOG_PATH("%s") "; unpack it there, or name its folder with " SHUM_LOG_COMMAND("-o") ".", CONFIG.FLAGS.openecs);
    }

    // a project's folder loses its last separator: on Windows, a backslash before a closing quote would keep the quote in the argument
    char *project = "";

    if (CONFIG.FLAGS.project != NULL)
    {
        project = SHU_UtilGetPath(CONFIG.FLAGS.project);
        usz length = strlen(project);

        while (length > 1 && (project[length - 1] == '/' || project[length - 1] == '\\'))
        {
            project[--length] = '\0';
        }

        project = SHU_UtilFormat(" \"%s\"", project);
    }

    // cmd, which runs the command on Windows, takes away its first and last quotes when it has more than two, so the command gets a pair of its own
    const char *wrap = SHUM_HOST_WINDOWS ? "\"" : "";
    SHU_UtilRun("%s\"%s\" --preset \"%s\"%s%s", wrap, openecs, SHU_UtilGetPath("preset.lua"), project, wrap);
}

/// @brief Adds the editor to the system's launcher, or removes it: OpenECS's --install and --uninstall with ONLR's preset (DESIGN 15.3,
/// OpenECS DESIGN 13.9). The entry names this repository's OpenECS and preset by their full paths, so moving the repository needs it again.
static void RunDesktop(void)
{
    const char *openecs = OpenECS();

    if (openecs == NULL)
    {
        SHU_UtilFail("OpenECS's release is not in " SHUM_LOG_PATH("%s") "; unpack it there, or name its folder with " SHUM_LOG_COMMAND("-o") ".", CONFIG.FLAGS.openecs);
    }

    const char *wrap = SHUM_HOST_WINDOWS ? "\"" : "";
    SHU_UtilRun("%s\"%s\" --preset \"%s\" %s%s", wrap, openecs, SHU_UtilGetPath("preset.lua"), CONFIG.FLAGS.desktop, wrap);
}

#pragma endregion Editor

#pragma region Tests

static bool IsTested(const char *name)
{
    for (int i = 0; i < CONFIG.FLAGS.tests.count; i++)
    {
        if (!strcmp(CONFIG.FLAGS.tests.values[i], name))
        {
            return true;
        }
    }

    return CONFIG.FLAGS.tests.count == 0;
}

/// @brief Prints the end of a failed test's log, without what OpenAL Soft says of the missing sound device.
static void PrintLogEnd(const char *text)
{
    const char *start = text + strlen(text);

    for (int lines = 0; start > text && lines < 40; start--)
    {
        lines += start[-1] == '\n';
    }

    printf("%s\n", start);
}

/// @brief The seconds since a fixed point, to time the tests.
static double Now(void)
{
    struct timespec now;
    timespec_get(&now, TIME_UTC);
    return (double)now.tv_sec + (double)now.tv_nsec / 1e9;
}

/// @brief A test stops after four minutes, with all that it started: the editor's slowest test takes about one on a computer of the checks.
#define TEST_LIMIT 240.0

/// @brief A sample's test: LÖVE's run of its test.lua, or OpenECS's of one of its editor's tests, editortest.lua or editortest_<part>.lua.
typedef struct Test
{
    char *name;   // the sample's name, such as gallery
    char *kind;   // what follows it when it is printed, such as ", the editor's test of git"
    char *log;    // its output, named from this folder
    char *folder; // where it runs, or NULL for this folder
    char *home;   // its own folder of the user's data, named from this folder, so tests that run at once share nothing
    char **args;  // the program, then its arguments, then NULL
    bool editor;  // it is a test of the editor, which takes longer, so it starts first
    bool started; // it was started, or could not start
    bool ended;   // it ended, or could not start
    bool late;    // it ran past TEST_LIMIT, and was stopped
    int code;     // its exit code, -1 when it did not end by itself or could not start
    double start; // when it started
    double end;   // when it ended
    i64 process;  // its process; on Windows, its handle
    i64 job;      // on Windows, the job that holds it, so it is stopped whole
} Test;

/// @brief Adds a test to the list, with the program and the arguments that end with NULL.
static void AddTest(Test test, const char *program, ...)
{
    if (CONFIG.TESTS.count == CONFIG.TESTS.capacity)
    {
        CONFIG.TESTS.capacity = CONFIG.TESTS.capacity == 0 ? 32 : CONFIG.TESTS.capacity * 2;
        CONFIG.TESTS.list = realloc(CONFIG.TESTS.list, (usz)CONFIG.TESTS.capacity * sizeof(Test));
    }

    test.args = calloc(16, sizeof(char *));
    int count = 0;
    test.args[count++] = SHU_UtilFormat("%s", program);
    va_list list;
    va_start(list, program);

    for (const char *arg = va_arg(list, const char *); arg != NULL && count < 15; arg = va_arg(list, const char *))
    {
        test.args[count++] = SHU_UtilFormat("%s", arg);
    }

    va_end(list);
    test.code = -1;
    test.process = -1;
    CONFIG.TESTS.list[CONFIG.TESTS.count++] = test;
}

/// @brief Sets the variables that a test runs with. The offscreen driver gives LÖVE a window that no screen shows, and OpenAL Soft's null
/// driver needs no sound device. The user's folders of data are the test's own, in build/tests/home/, so a test reads nothing of this
/// computer's, such as ONLR's runtimes or OpenECS's settings, writes nothing there, and shares nothing with a test that runs beside it.
/// ONLR_RUNTIMES names the file that the editor's export test writes, so LÖVE's runtimes are downloaded from the test's own server, not
/// from ONLR's release (DESIGN 15.2, 16).
static void SetTestVariables(const Test *test)
{
    const char *home = SHU_UtilGetPath(test->home);
    const char *names[][2] = {
        {"LOVE", CONFIG.FLAGS.love},
        {"XDG_DATA_HOME", SHU_UtilFormat("%sdata", home)},
        {"ONLR_RUNTIMES", SHU_UtilFormat("%sruntimes.lua", home)},
        {"ALSOFT_DRIVERS", "null"},
#if SHUM_HOST_WINDOWS
        // LÖVE keeps a game's data in APPDATA on Windows. Its window shows on the computer's own desktop, as its SDL 2 has no offscreen driver
        // there; the editor's SDL 3, which reads this name, has one
        {"APPDATA", SHU_UtilFormat("%sdata", home)},
        {"SDL_VIDEO_DRIVER", "offscreen"},
#else
        {"SDL_VIDEODRIVER", "offscreen"},
#endif
    };

    for (usz i = 0; i < sizeof(names) / sizeof(names[0]); i++)
    {
#if SHUM_HOST_WINDOWS
        SetEnvironmentVariableA(names[i][0], names[i][1]);
#else
        setenv(names[i][0], names[i][1], 1);
#endif
    }
}

/// @brief Starts a test, its output going to its log, in a group of its own (a job on Windows), which TEST_LIMIT stops whole.
/// No shell reads its command, so a path of any name passes as it is.
#if SHUM_HOST_WINDOWS
// An argument of a Windows command line, quoted as a program's C runtime reads it back: the backslashes before a quote are doubled and
// the quote escaped, and so are those at the end, before the closing quote, so a folder that ends with \ is not joined to the next
static char *QuoteArgument(const char *text)
{
    size_t length = strlen(text);
    char *out = malloc(length * 2 + 3);
    size_t at = 0;
    out[at++] = '"';

    for (size_t i = 0;; i++)
    {
        size_t slashes = 0;

        while (text[i] == '\\')
        {
            slashes++;
            i++;
        }

        if (text[i] == '\0')
        {
            for (size_t k = 0; k < slashes * 2; k++)
            {
                out[at++] = '\\';
            }

            break;
        }

        for (size_t k = 0; k < (text[i] == '"' ? slashes * 2 + 1 : slashes); k++)
        {
            out[at++] = '\\';
        }

        out[at++] = text[i];
    }

    out[at++] = '"';
    out[at] = '\0';
    return out;
}
#endif

static void StartTest(Test *test)
{
    test->started = true;
    test->start = Now();
    SHU_UtilCreateDirectory(SHU_UtilFormat("%sdata/", test->home));

#if SHUM_HOST_WINDOWS
    // the variables are set in this process, which the test takes them from as it starts; the next test sets its own
    SetTestVariables(test);
    char *line = QuoteArgument(test->args[0]);

    for (int i = 1; test->args[i] != NULL; i++)
    {
        line = SHU_UtilFormat("%s %s", line, QuoteArgument(test->args[i]));
    }

    SECURITY_ATTRIBUTES inherited = {.nLength = sizeof(inherited), .bInheritHandle = TRUE};
    HANDLE log = CreateFileA(SHU_UtilGetPath(test->log), GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, &inherited, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    HANDLE job = CreateJobObjectA(NULL, NULL);
    STARTUPINFOA startup = {.cb = sizeof(startup), .dwFlags = STARTF_USESTDHANDLES, .hStdInput = GetStdHandle(STD_INPUT_HANDLE), .hStdOutput = log, .hStdError = log};
    PROCESS_INFORMATION info = {0};
    bool started = log != INVALID_HANDLE_VALUE && job != NULL &&
                   CreateProcessA(NULL, line, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, test->folder, &startup, &info) && AssignProcessToJobObject(job, info.hProcess);

    if (log != INVALID_HANDLE_VALUE)
    {
        CloseHandle(log);
    }

    if (!started)
    {
        if (info.hProcess != NULL)
        {
            TerminateProcess(info.hProcess, 1);
            CloseHandle(info.hThread);
            CloseHandle(info.hProcess);
        }

        if (job != NULL)
        {
            CloseHandle(job);
        }

        test->ended = true;
        test->end = Now();
        return;
    }

    ResumeThread(info.hThread);
    CloseHandle(info.hThread);
    test->process = (i64)(intptr_t)info.hProcess;
    test->job = (i64)(intptr_t)job;
#else
    fflush(stdout);
    pid_t pid = fork();

    if (pid == 0)
    {
        setpgid(0, 0);
        SetTestVariables(test);
        int log = open(SHU_UtilGetPath(test->log), O_WRONLY | O_CREAT | O_TRUNC, 0644);

        if (log < 0 || (test->folder != NULL && chdir(test->folder) != 0))
        {
            _exit(127);
        }

        // PWD names the folder it runs in, as a shell's cd sets it, without a separator at its end; a program that asks for its folder may get PWD as it is
        if (test->folder != NULL)
        {
            setenv("PWD", test->folder, 1);
        }

        dup2(log, STDOUT_FILENO);
        dup2(log, STDERR_FILENO);
        close(log);
        execvp(test->args[0], test->args);
        _exit(127);
    }

    // both sides set the group, so it is set before either goes on
    if (pid > 0)
    {
        setpgid(pid, pid);
        test->process = (i64)pid;
    }
    else
    {
        test->ended = true;
        test->end = Now();
    }
#endif
}

/// @brief Stops the running tests that ran past TEST_LIMIT, with all that they started.
static void StopLateTests(void)
{
    double now = Now();

    for (int i = 0; i < CONFIG.TESTS.count; i++)
    {
        Test *test = &CONFIG.TESTS.list[i];

        if (test->started && !test->ended && !test->late && now - test->start > TEST_LIMIT)
        {
            test->late = true;
#if SHUM_HOST_WINDOWS
            TerminateJobObject((HANDLE)(intptr_t)test->job, 1);
#else
            kill(-(pid_t)test->process, SIGKILL);
#endif
        }
    }
}

/// @brief Waits until one of the running tests ends, and notes its end and its exit code; stops those that run past TEST_LIMIT.
static void WaitForTest(void)
{
#if SHUM_HOST_WINDOWS
    HANDLE handles[MAXIMUM_WAIT_OBJECTS];
    int indices[MAXIMUM_WAIT_OBJECTS];

    while (true)
    {
        DWORD count = 0;

        for (int i = 0; i < CONFIG.TESTS.count && count < MAXIMUM_WAIT_OBJECTS; i++)
        {
            if (CONFIG.TESTS.list[i].started && !CONFIG.TESTS.list[i].ended)
            {
                indices[count] = i;
                handles[count++] = (HANDLE)(intptr_t)CONFIG.TESTS.list[i].process;
            }
        }

        DWORD ended = WaitForMultipleObjects(count, handles, FALSE, 500);

        if (ended == WAIT_TIMEOUT || ended >= WAIT_OBJECT_0 + count)
        {
            StopLateTests();
            continue;
        }

        Test *test = &CONFIG.TESTS.list[indices[ended - WAIT_OBJECT_0]];
        DWORD code = 0;
        test->code = GetExitCodeProcess((HANDLE)(intptr_t)test->process, &code) ? (int)code : -1;
        CloseHandle((HANDLE)(intptr_t)test->process);
        // what the test started and left running, such as a runner of samples/link, stops with it, as its process group does elsewhere
        TerminateJobObject((HANDLE)(intptr_t)test->job, 1);
        CloseHandle((HANDLE)(intptr_t)test->job);
        test->ended = true;
        test->end = Now();
        return;
    }
#else
    while (true)
    {
        int status = 0;
        pid_t pid = waitpid(-1, &status, WNOHANG);

        if (pid == -1 && errno == EINTR)
        {
            continue;
        }

        if (pid == -1)
        {
            SHU_UtilFail("the tests cannot be waited for: %s", strerror(errno));
        }

        if (pid == 0)
        {
            StopLateTests();
            nanosleep(&(struct timespec){.tv_nsec = 50 * 1000 * 1000}, NULL);
            continue;
        }

        for (int i = 0; i < CONFIG.TESTS.count; i++)
        {
            Test *test = &CONFIG.TESTS.list[i];

            if (test->started && !test->ended && test->process == (i64)pid)
            {
                test->code = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
                test->ended = true;
                test->end = Now();
                // what the test left running, such as the editor's preview, is stopped with it
                kill(-pid, SIGKILL);
                return;
            }
        }
    }
#endif
}

/// @brief Counts a test, and prints pass or FAIL for it with the seconds that it took, then the lines that it reports with "report: ",
/// or the end of its log.
static void PrintTest(const Test *test)
{
    SHUSlice output = SHU_UtilReadFile(test->log);
    const char *text = output.data != NULL ? output.data : "";
    double seconds = test->end - test->start;
    CONFIG.TESTS.run++;

    if (!test->late && test->code == 0)
    {
        printf("pass %s%s (%.1f s)\n", test->name, test->kind, seconds);

        for (const char *line = text; line != NULL && *line != '\0'; line = strchr(line, '\n') != NULL ? strchr(line, '\n') + 1 : NULL)
        {
            if (!strncmp(line, "report: ", 8))
            {
                const char *end = strchr(line, '\n');
                printf("  %s: %.*s\n", test->name, (int)((end != NULL ? end : line + strlen(line)) - line - 8), line + 8);
            }
        }
    }
    else
    {
        CONFIG.TESTS.failed++;
        printf("FAIL %s%s (%.1f s)%s\n", test->name, test->kind, seconds, test->late ? ", stopped after four minutes" : "");
        PrintLogEnd(text);
    }

    fflush(stdout);
    free(output.data);
}

/// @brief Adds a test of the editor of a sample: editortest.lua, or editortest_<part>.lua, a part that runs beside the others. Each is an
/// OpenECS test, which runs on a copy of the sample of its own, since it writes the sample's files. The test of the Android
/// build runs on Linux only: its stand-ins for the JDK and the Android SDK are scripts of a POSIX shell.
static void AddEditorTest(const char *path, SHUFileType type, void *data)
{
    const char *name = data;
    const char *file = path + strlen(path);

    while (file > path && file[-1] != '/' && file[-1] != SHUM_PATH_SEPARATOR)
    {
        file--;
    }

    usz length = strlen(file);
    bool named = type == SHUFileType_Regular && length >= 14 && strncmp(file, "editortest", 10) == 0 && strcmp(file + length - 4, ".lua") == 0;

    if (!named || (length > 14 && (file[10] != '_' || length == 15)))
    {
        return;
    }

    const char *openecs = OpenECS();

    if (openecs == NULL)
    {
        CONFIG.TESTS.skipped = true;
        return;
    }

    // the part's name, such as git of editortest_git.lua; editortest.lua has none
    char *part = length > 14 ? SHU_UtilFormat("%.*s", (int)(length - 15), file + 11) : "";

    if (SHUM_HOST_WINDOWS && strcmp(part, "android") == 0)
    {
        return;
    }

    char *id = part[0] != '\0' ? SHU_UtilFormat("%s-%s", name, part) : SHU_UtilFormat("%s", name);
    char *work = SHU_UtilFormat("build/tests/work/%s/", id);
    CopyFolder(SHU_UtilFormat("samples/%s/", name), work);
    // What the editor kept for the sample on this computer, such as snapping, is not the sample's.
    SHU_UtilDeleteFile(SHU_UtilFormat("%s.onlr/", work));
    char *log = SHU_UtilFormat("build/tests/%s.editor.log", id);
    SHU_UtilWriteFile(log, (SHUSliceView){.data = "", .size = 0});
    AddTest((Test){.name = SHU_UtilFormat("%s", name),
                   .kind = part[0] != '\0' ? SHU_UtilFormat(", the editor's test of %s", part) : ", the editor's test",
                   .log = log,
                   .folder = SHU_UtilGetPath(SHU_UtilFormat("build/tests/work/%s", id)),
                   .home = SHU_UtilFormat("build/tests/home/%s.editor/", id),
                   .editor = true},
            openecs, "--test", SHU_UtilFormat("%s", file), NULL);
}

/// @brief Adds a sample's tests. Its test of the engine is its test.lua: LÖVE runs the sample with --test, and the sample checks itself.
/// Its tests of the editor are its editortest.lua and editortest_<part>.lua files.
static void AddSampleTests(const char *path, SHUFileType type, void *data)
{
    (void)data;

    if (type != SHUFileType_Directory)
    {
        return;
    }

    // the sample's name: its folder's, without the separator at its end
    const char *end = path + strlen(path) - 1;
    const char *start = end;

    while (start > path && start[-1] != '/' && start[-1] != SHUM_PATH_SEPARATOR)
    {
        start--;
    }

    char *name = SHU_UtilFormat("%.*s", (int)(end - start), start);

    if (!IsTested(name))
    {
        return;
    }

    SHU_UtilListDirectory(path, false, AddEditorTest, name);

    if (SHU_UtilFileExists(SHU_UtilFormat("%stest.lua", path)) == SHUFileType_Regular)
    {
        char *log = SHU_UtilFormat("build/tests/%s.log", name);
        SHU_UtilWriteFile(log, (SHUSliceView){.data = "", .size = 0});
        AddTest((Test){.name = name, .kind = "", .log = log, .home = SHU_UtilFormat("build/tests/home/%s/", name)}, CONFIG.FLAGS.love,
                SHU_UtilGetPath(path), "--test", NULL);
    }
}

// the samples are the tests (DESIGN 16): -j run at once, the editor's first, as they take the longest, and the tests of the engine beside
// them; each is printed in the samples' order, once it and those before it ended
static void RunTests(void)
{
    SHU_UtilDeleteFile("build/tests/home/");
    SHU_UtilCreateDirectory("build/tests/work/");
    SHU_UtilCreateDirectory("build/tests/home/");
    SHU_UtilListDirectory("samples/", false, AddSampleTests, NULL);

    if (CONFIG.TESTS.count == 0 && !CONFIG.TESTS.skipped)
    {
        SHU_UtilFail("no test is found in " SHUM_LOG_PATH("samples/") ".");
    }

    int running = 0;
    int printed = 0;

    while (printed < CONFIG.TESTS.count)
    {
        for (int pass = 0; pass < 2; pass++)
        {
            for (int i = 0; i < CONFIG.TESTS.count && running < CONFIG.TESTS.jobs; i++)
            {
                Test *test = &CONFIG.TESTS.list[i];

                if (!test->started && test->editor == (pass == 0))
                {
                    StartTest(test);
                    running += !test->ended;
                }
            }
        }

        if (running > 0 && !CONFIG.TESTS.list[printed].ended)
        {
            WaitForTest();
            running--;
        }

        while (printed < CONFIG.TESTS.count && CONFIG.TESTS.list[printed].ended)
        {
            PrintTest(&CONFIG.TESTS.list[printed++]);
        }
    }

    if (CONFIG.TESTS.skipped)
    {
        SHU_UtilWarn("the editor's tests are skipped: OpenECS's release is not in " SHUM_LOG_PATH("%s") ".", CONFIG.FLAGS.openecs);
    }

    if (CONFIG.TESTS.failed > 0)
    {
        SHU_UtilFail("%d of %d tests failed.", CONFIG.TESTS.failed, CONFIG.TESTS.run);
    }

    SHU_UtilLog("all %d tests passed.", CONFIG.TESTS.run);
}

#pragma endregion Tests
