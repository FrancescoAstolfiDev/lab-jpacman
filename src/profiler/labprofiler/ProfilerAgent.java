package labprofiler;

import java.lang.instrument.ClassFileTransformer;
import java.lang.instrument.Instrumentation;
import java.security.ProtectionDomain;

import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassVisitor;
import org.objectweb.asm.ClassWriter;
import org.objectweb.asm.MethodVisitor;
import org.objectweb.asm.Opcodes;

/**
 * Agent che inserisce Profiler.enter/exit in tutti i metodi delle classi di JPacman
 * (nl/tudelft/jpacman/), esclusi costruttori, inizializzatori statici, metodi sintetici (lambda),
 * i metodi aggiunti da CROCHET (nome con "crij" o "CRIJ", per checkpoint e rollback) e la suite in-vivo. In InVivoLiveGameSuite.runAll inserisce invece sessionEnter/sessionExit,
 * per non contare come chiamate del gioco quelle fatte dalla suite.
 *
 * Va caricato dopo gli agent di GROUCHO, cosi' strumenta il codice gia' modificato da loro.
 * Uso: -javaagent:labprofiler.jar=<directory dei risultati>
 */
public final class ProfilerAgent {

	private static final String TARGET = "nl/tudelft/jpacman/";
	private static final String SUITE_PACKAGE = "nl/tudelft/jpacman/invivo/";
	private static final String SUITE_CLASS = "nl/tudelft/jpacman/invivo/InVivoLiveGameSuite";
	private static final String PROFILER = "labprofiler/Profiler";

	private ProfilerAgent() {
	}

	public static void premain(String args, Instrumentation inst) {
		final String dir = (args == null || args.isEmpty()) ? "." : args;
		inst.addTransformer(new Transformer());
		Runtime.getRuntime().addShutdownHook(new Thread("profiler-dump") {
			@Override
			public void run() {
				Profiler.dump(dir);
			}
		});
		System.out.println("[Profiler] attivo, risultati in " + dir);
	}

	private static final class Transformer implements ClassFileTransformer {
		@Override
		public byte[] transform(ClassLoader loader, String className, Class<?> redefined,
				ProtectionDomain domain, byte[] bytes) {
			if (className == null || !className.startsWith(TARGET)) {
				return null;
			}
			boolean suite = className.equals(SUITE_CLASS);
			if (className.startsWith(SUITE_PACKAGE) && !suite) {
				return null;
			}
			try {
				ClassReader reader = new ClassReader(bytes);
				ClassWriter writer = new ClassWriter(reader, ClassWriter.COMPUTE_MAXS);
				reader.accept(new ProfilingClassVisitor(writer, className, suite), 0);
				return writer.toByteArray();
			} catch (RuntimeException e) {
				System.err.println("[Profiler] classe non strumentata " + className + ": " + e);
				return null;
			}
		}
	}

	private static final class ProfilingClassVisitor extends ClassVisitor {
		private final String className;
		private final boolean suite;

		ProfilingClassVisitor(ClassVisitor cv, String className, boolean suite) {
			super(Opcodes.ASM5, cv);
			this.className = className;
			this.suite = suite;
		}

		@Override
		public MethodVisitor visitMethod(int access, String name, String desc, String signature, String[] exceptions) {
			MethodVisitor mv = super.visitMethod(access, name, desc, signature, exceptions);
			if ((access & (Opcodes.ACC_ABSTRACT | Opcodes.ACC_NATIVE | Opcodes.ACC_SYNTHETIC)) != 0
					|| name.startsWith("<") || name.toLowerCase().contains("crij")) {
				return mv;
			}
			if (this.suite) {
				return name.equals("runAll") ? new SessionMethodVisitor(mv) : mv;
			}
			int id = Profiler.register(this.className.replace('/', '.') + "." + name + desc);
			return new ProfilingMethodVisitor(mv, id);
		}
	}

	/** Inserisce enter(id) all'ingresso e exit(id) prima di ogni return e throw. */
	private static final class ProfilingMethodVisitor extends MethodVisitor {
		private final int id;

		ProfilingMethodVisitor(MethodVisitor mv, int id) {
			super(Opcodes.ASM5, mv);
			this.id = id;
		}

		@Override
		public void visitCode() {
			super.visitCode();
			this.call("enter");
		}

		@Override
		public void visitInsn(int opcode) {
			if ((opcode >= Opcodes.IRETURN && opcode <= Opcodes.RETURN) || opcode == Opcodes.ATHROW) {
				this.call("exit");
			}
			super.visitInsn(opcode);
		}

		private void call(String method) {
			super.visitLdcInsn(Integer.valueOf(this.id));
			super.visitMethodInsn(Opcodes.INVOKESTATIC, PROFILER, method, "(I)V", false);
		}
	}

	/** Segna l'inizio e la fine della suite in-vivo. */
	private static final class SessionMethodVisitor extends MethodVisitor {
		SessionMethodVisitor(MethodVisitor mv) {
			super(Opcodes.ASM5, mv);
		}

		@Override
		public void visitCode() {
			super.visitCode();
			super.visitMethodInsn(Opcodes.INVOKESTATIC, PROFILER, "sessionEnter", "()V", false);
		}

		@Override
		public void visitInsn(int opcode) {
			if ((opcode >= Opcodes.IRETURN && opcode <= Opcodes.RETURN) || opcode == Opcodes.ATHROW) {
				super.visitMethodInsn(Opcodes.INVOKESTATIC, PROFILER, "sessionExit", "()V", false);
			}
			super.visitInsn(opcode);
		}
	}
}
